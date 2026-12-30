package game.update;

import java.io.*;
import java.util.concurrent.Executor;
import java.security.MessageDigest;
import java.util.concurrent.atomic.AtomicBoolean;

/** Single-process, memory-only offer. All disk/network/package parsing goes through a serial executor. */
final class UpdateFlow {
    static final class Problem extends IOException { final String reason; Problem(String why){super(why);reason=why;} }
    static final class Token {
        private final AtomicBoolean cancelled=new AtomicBoolean();
        private Runnable abort;
        void check() throws IOException {if(cancelled.get()) throw new IOException("cancelled");}
        synchronized void hook(Runnable v)throws IOException {check(); abort=v;}
        synchronized void unhook(){abort=null;}
        void cancel(){
            Runnable r; synchronized(this){cancelled.set(true);r=abort;abort=null;}
            // A vendor HTTP disconnect may block. Do not call it on the Godot/UI thread.
            if(r!=null){Thread t=new Thread(r,"PickaxeUpdateCancel");t.setDaemon(true);t.start();}
        }
    }
    static final class Offer {
        final String version,notes,digest;final long code,bytes;final boolean sumFile;
        Offer(String v,long c,String n,long b,String d,boolean s){version=v;code=c;notes=n;bytes=b;digest=d;sumFile=s;}
    }
    static final class View {
        final String state,reason;final Offer offer;final long received;
        View(String s,String r,Offer o,long n){state=s;reason=r;offer=o;received=n;}
    }
    interface IO {
        Offer latest(Token token)throws Exception; String sum(Offer offer,Token token)throws Exception;
        InputStream apk(Offer offer,Token token)throws Exception; boolean enoughSpace(long n); File privateDir();
        void archive(File f,Offer o)throws Exception; boolean allowed();void permission()throws Exception;void install(File f,Offer o)throws Exception;
    }
    private final IO io;private final Executor serial;
    private Token token; private boolean entered,visible; private Offer offer;
    private String state="idle",reason="",verifiedDigest="";
    private long received;
    UpdateFlow(IO platform,Executor worker){io=platform;serial=worker;}
    synchronized View read(){return new View(state,reason,offer,received);}
    synchronized boolean mayLaunch(){return visible && state.equals("installing");}
    synchronized boolean mayAskPermission(){return visible && state.equals("permission");}
    synchronized void permissionFailed(){if(state.equals("permission")){set("error");reason="install";serial.execute(this::clean);}}
    private synchronized boolean current(Token t){return visible && token==t;}
    private void stop(){if(token!=null){token.cancel();token=null;}}
    private void set(String s){state=s;reason="";}
    private void clean(){
        File dir=io.privateDir(); if(dir==null)return;
        // Only these two private updater-owned names; never touch saves, downloads or siblings.
        new File(dir,"pending.part").delete(); new File(dir,"verified.apk").delete();
    }
    synchronized void menu(boolean safe){
        visible=safe;
        if(!safe){
            if(state.equals("checking")){ stop();set("idle");}
            else if(state.equals("downloading")||state.equals("verifying"))cancel();
            return;
        }
        if(entered)return;
        entered=true;set("checking");final Token t=token=new Token();
        serial.execute(()->{
            clean(); if(!current(t))return;
            Offer found=null;try{found=io.latest(t);}catch(Exception ignored){}finally{t.unhook();}
            synchronized(this){if(!current(t))return;token=null;offer=found;set(found==null?"idle":"available");}
        });
    }
    synchronized void cancel(){
        if(!state.equals("downloading")&&!state.equals("verifying"))return;
        stop();verifiedDigest="";received=0;set(offer==null?"idle":"available");serial.execute(this::clean);
    }
    synchronized void dismiss(){
        if(!("available".equals(state)||"error".equals(state)||"ready".equals(state)||"permission".equals(state)))return;
        stop();offer=null;received=0;verifiedDigest="";set("idle");serial.execute(this::clean);
    }
    private static File checkedPath(File dir,String name)throws IOException{
        if(dir==null || (!dir.isDirectory()&&!dir.mkdirs()))throw new Problem("storage");
        File f=new File(dir,name);
        if(!dir.getCanonicalFile().equals(f.getCanonicalFile().getParentFile()))throw new Problem("storage");
        return f;
    }
    static String hex(byte[] b){final char[] digits="0123456789abcdef".toCharArray(),out=new char[b.length*2];
        for(int i=0;i<b.length;i++){out[i*2]=digits[(b[i]&255)>>>4];out[i*2+1]=digits[b[i]&15];}return new String(out);}
    private static String hash(File f,Token t,long expected)throws Exception {
        if(!f.isFile()||f.length()!=expected)throw new Problem("integrity");
        MessageDigest md=MessageDigest.getInstance("SHA-256");byte[] b=new byte[65536];long total=0;
        try(InputStream in=new BufferedInputStream(new FileInputStream(f))){
            for(int n;(n=in.read(b))!=-1;){t.check();total+=n;if(total>expected)throw new Problem("integrity");md.update(b,0,n);}
        }return total==expected?hex(md.digest()):"";
    }
    synchronized void download(){
        if(!visible || offer==null || !(state.equals("available")||state.equals("error"))) return;
        stop();verifiedDigest="";received=0;set("downloading");final Token t=token=new Token();final Offer o=offer;
        serial.execute(()->downloadWorker(o,t));
    }
    private void downloadWorker(Offer o,Token t){
        if(!current(t))return;clean();boolean retained=false;String stageReason="network";
        try {
            t.check();
            if(!UpdatePolicy.size(o.bytes))throw new Problem("integrity");
            File dir=io.privateDir(),part=checkedPath(dir,"pending.part"),apk=checkedPath(dir,"verified.apk");
            if(!io.enoughSpace(o.bytes))throw new Problem("storage");
            String expected=o.digest;
            if(expected.isEmpty()&&o.sumFile)expected=io.sum(o,t);
            if(!UpdatePolicy.assetDigest("sha256:"+expected).equals(expected)||expected.isEmpty())throw new Problem("integrity");
            t.check();long total=0;MessageDigest md=MessageDigest.getInstance("SHA-256");byte[] b=new byte[65536];
            try(InputStream in=io.apk(o,t)){
                FileOutputStream raw;
                try{raw=new FileOutputStream(part);}catch(IOException e){throw new Problem("storage");}
                try(FileOutputStream dst=raw){
                    for(int n;(n=in.read(b))!=-1;){
                        t.check();if(n==0)continue;total+=n;if(total>o.bytes)throw new Problem("integrity");
                        try{dst.write(b,0,n);}catch(IOException e){throw new Problem("storage");}
                        md.update(b,0,n); synchronized(this){if(!current(t))return;received=total;}
                    }
                    try{dst.getFD().sync();}catch(IOException e){throw new Problem("storage");}
                }
            }finally{t.unhook();}
            if(total!=o.bytes || !hex(md.digest()).equals(expected))throw new Problem("integrity");
            synchronized(this){if(!current(t))return;set("verifying");}
            stageReason="incompatible";io.archive(part,o);t.check();
            if(!part.renameTo(apk))throw new Problem("storage");
            synchronized(this){if(!current(t))return;verifiedDigest=expected;token=null;set("ready");retained=true;}
        }catch(Exception e){synchronized(this){if(current(t)){token=null;set("error");reason=(e instanceof Problem)?((Problem)e).reason:stageReason;}}}
        finally{t.unhook();if(!retained)clean();}
    }
    synchronized void install(){
        if(!visible || offer==null || !(state.equals("ready")||state.equals("permission")))return;
        if(!io.allowed()){
            set("permission");
            try{io.permission();}catch(Exception e){set("error");reason="install";serial.execute(this::clean);}return;
        }
        final Token t=token=new Token();final Offer o=offer;final String expected=verifiedDigest;set("verifying");
        serial.execute(()->{
            if(!current(t))return;
            try {
                File apk=checkedPath(io.privateDir(),"verified.apk");if(expected.isEmpty()||!expected.equals(hash(apk,t,o.bytes)))throw new Problem("integrity");
                t.check();io.archive(apk,o);t.check();
                synchronized(this){if(!current(t))return;set("installing");}
                io.install(apk,o);
                synchronized(this){if(token==t)token=null;}
            }catch(Exception e){synchronized(this){if(token==t){token=null;set("error");reason=e instanceof Problem?((Problem)e).reason:"install";}}clean();}
        });
    }
    synchronized void returnedFromInstaller(){
        if(state.equals("installing") || (state.equals("permission") && io.allowed()))set("ready");
    }
}
