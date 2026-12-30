package game.update;

import java.io.*;
import java.util.ArrayDeque;
import java.util.Arrays;
import java.util.concurrent.Executor;
import java.nio.file.Files;
import java.security.MessageDigest;

public final class FlowTest {
    static int checks;
    static void t(boolean v) {checks++; if(!v) throw new AssertionError("case "+checks);}
    static final class Queue implements Executor {
        ArrayDeque<Runnable> q=new ArrayDeque<>(); public void execute(Runnable r){q.add(r);} void tick(){while(!q.isEmpty()) q.remove().run();}
    }
    static final class Fake implements UpdateFlow.IO {
        final File dir; byte[] apk=new byte[(int)UpdatePolicy.MIN_APK]; String announced="";
        int checks, downloads, verified, launched, permission; boolean corrupt,compatible=true, offline,allowed=true;
        boolean noSpace; long code=37; String name="0.5.29"; int forcedSize=0; UpdateFlow flow;
        Fake(File f)throws Exception {dir=f; Arrays.fill(apk,(byte)72);announced=UpdateFlow.hex(MessageDigest.getInstance("SHA-256").digest(apk));}
        public UpdateFlow.Offer latest(UpdateFlow.Token token)throws Exception {
            checks++; if(offline) throw new IOException("offline");
            return new UpdateFlow.Offer(name,code,"",apk.length,announced,false);
        }
        public InputStream apk(UpdateFlow.Offer o,UpdateFlow.Token token)throws IOException {
            downloads++;byte[] bytes=apk.clone(); if(corrupt) bytes[3]=0; return new ByteArrayInputStream(bytes,0,forcedSize==0?bytes.length:forcedSize);
        }
        public String sum(UpdateFlow.Offer offer,UpdateFlow.Token token){return announced;}
        public boolean enoughSpace(long n){return !noSpace;} public File privateDir(){return dir;}
        public void archive(File f,UpdateFlow.Offer o)throws Exception { verified++;if(!compatible) throw new UpdateFlow.Problem("incompatible"); }
        public boolean allowed(){return allowed;}
        public void install(File f, UpdateFlow.Offer o)throws Exception {launched++;}
        public void permission() {permission++;}
    }
    static void state(UpdateFlow f,String s){t(f.read().state.equals(s));}
    static void rm(File d){File[] files=d.listFiles();if(files!=null)for(File f:files) f.delete();d.delete();}
    public static void main(String[] args)throws Exception {
        File root=Files.createTempDirectory("pickaxe-updater-test").toFile();
        try {
            Queue q=new Queue();Fake p=new Fake(root);UpdateFlow f=new UpdateFlow(p,q);p.flow=f;
            f.menu(false);q.tick();t(p.checks==0); f.menu(true);state(f,"checking");t(p.downloads==0);
            q.tick();state(f,"available");t(p.downloads==0);f.menu(false);f.menu(true);q.tick();t(p.checks==1);
            f.download();state(f,"downloading");f.cancel();q.tick();state(f,"available");t(p.downloads==0);t(root.list().length==0);
            f.download();q.tick();state(f,"ready");t(p.verified==1 && p.launched==0);
            p.allowed=false;f.install();state(f,"permission");t(p.permission==1 && p.launched==0);
            p.allowed=true;f.install();q.tick();state(f,"installing");t(p.launched==1 && p.verified==2);
            f.returnedFromInstaller();state(f,"ready");f.dismiss();state(f,"idle");q.tick();t(root.list().length==0);
            f.menu(false);f.menu(true);q.tick();t(p.checks==1);
            p=new Fake(root);f=new UpdateFlow(p,q);p.flow=f;p.offline=true;f.menu(true);q.tick();state(f,"idle");t(p.downloads==0);
            p=new Fake(root);f=new UpdateFlow(p,q);p.flow=f;f.menu(true);f.menu(false);q.tick();state(f,"idle");t(p.checks==0);
            p=new Fake(root);f=new UpdateFlow(p,q);p.flow=f;f.menu(true);q.tick();p.corrupt=true;f.download();q.tick();state(f,"error");t(f.read().reason.equals("integrity") && p.verified==0 && p.launched==0);t(root.list().length==0);
            p.corrupt=false;p.forcedSize=p.apk.length-3;f.download();q.tick();state(f,"error");t(p.verified==0);
            p.forcedSize=0;p.compatible=false;f.download();q.tick();state(f,"error");t(f.read().reason.equals("incompatible"));
            p.compatible=true;p.noSpace=true;f.download();q.tick();state(f,"error");t(f.read().reason.equals("storage"));
            p.noSpace=false;f.download();q.tick();state(f,"ready");for(File x:root.listFiles())try(RandomAccessFile r=new RandomAccessFile(x,"rw")){r.seek(111);r.write(3);}
            f.install();q.tick();state(f,"error");t(p.launched==0);t(root.list().length==0);
            p=new Fake(root);f=new UpdateFlow(p,q);p.flow=f;f.menu(true);q.tick();f.download();f.menu(false);q.tick();state(f,"available");t(p.downloads==0);
            f.menu(true);q.tick();t(p.checks==1); f.download();q.tick();state(f,"ready");f.dismiss();q.tick();t(root.list().length==0);
            System.out.println("OK mocked flow: "+checks+" checks");
        } finally {rm(root);}
    }
}
