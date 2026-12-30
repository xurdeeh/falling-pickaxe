package game.update;

import android.app.Activity;
import android.content.*;
import android.content.pm.*;
import android.net.Uri;
import android.os.Build;
import android.os.Looper;
import android.provider.Settings;
import org.json.JSONObject;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.lang.ref.WeakReference;

/** Godot JavaClassWrapper bridge: public static methods only. Never requests storage or silently installs. */
public final class GameUpdater {
    private static volatile UpdateFlow flow;
    private static volatile WeakReference<Activity> screen=new WeakReference<>(null);
    private GameUpdater(){}
    public static synchronized void menu(Activity a,boolean visible){
        if(a==null || !UpdatePolicy.PKG.equals(a.getPackageName()))return;
        screen=new WeakReference<>(a);
        if(flow==null){
            if(!visible)return;
            ExecutorService serial=Executors.newSingleThreadExecutor(r->{Thread t=new Thread(r,"PickaxeUpdate");t.setDaemon(true);return t;});
            flow=new UpdateFlow(new Device(a.getApplicationContext()),serial);
        }
        flow.menu(visible);
    }
    public static void download(){if(flow!=null)flow.download();}
    public static void cancel(){if(flow!=null)flow.cancel();}
    public static void install(){if(flow!=null)flow.install();}
    public static void dismiss(){if(flow!=null)flow.dismiss();}
    public static void returned(){if(flow!=null)flow.returnedFromInstaller();}
    public static String view(){
        JSONObject o=new JSONObject();try{
            UpdateFlow.View v=flow==null?new UpdateFlow.View("idle","",null,0):flow.read();UpdateFlow.Offer a=v.offer;
            o.put("state",v.state);o.put("reason",v.reason);o.put("version",a==null?"":a.version);o.put("notes",a==null?"":a.notes);
            o.put("size_bytes",a==null?0:a.bytes);o.put("received_bytes",v.received);
        }catch(Exception ignored){}return o.toString();
    }
    private static final class Device implements UpdateFlow.IO {
        private final Context ctx;private final PackageManager pm;private final File dir;
        Device(Context c){ctx=c;pm=c.getPackageManager();dir=new File(c.getFilesDir(),"pickaxe-release-update");}
        public File privateDir(){return dir;}
        public boolean enoughSpace(long n){return ctx.getFilesDir().getUsableSpace()>=n+(16L<<20);}
        @SuppressWarnings("deprecation") private int flags(){return Build.VERSION.SDK_INT>=28?PackageManager.GET_SIGNING_CERTIFICATES:PackageManager.GET_SIGNATURES;}
        @SuppressWarnings("deprecation") private long code(PackageInfo p){return Build.VERSION.SDK_INT>=28?p.getLongVersionCode():p.versionCode;}
        public UpdateFlow.Offer latest(UpdateFlow.Token t)throws Exception{
            PackageInfo ours=pm.getPackageInfo(UpdatePolicy.PKG,0);if(!UpdatePolicy.PKG.equals(ours.packageName))return null;
            return GitHubRelease.latest(ours.versionName,code(ours),t);
        }
        public String sum(UpdateFlow.Offer o,UpdateFlow.Token t)throws Exception{return GitHubRelease.checksum(o,t);}
        public InputStream apk(UpdateFlow.Offer o,UpdateFlow.Token t)throws Exception{return GitHubRelease.apk(o,t);}
        @SuppressWarnings("deprecation") private byte[][] signers(PackageInfo p){
            Signature[] s;
            if(Build.VERSION.SDK_INT>=28){if(p.signingInfo==null)return null;s=p.signingInfo.getApkContentsSigners();}
            else s=p.signatures;
            if(s==null)return null;byte[][] raw=new byte[s.length][];
            for(int i=0;i<s.length;i++){if(s[i]==null)return null;raw[i]=s[i].toByteArray();}return raw;
        }
        @SuppressWarnings("deprecation") public void archive(File f,UpdateFlow.Offer o)throws Exception {
            if(!f.isFile() || !f.getParentFile().getCanonicalFile().equals(dir.getCanonicalFile())
                || f.length()!=o.bytes || !UpdatePolicy.size(f.length()))throw new UpdateFlow.Problem("integrity");
            Set<String> natives=new HashSet<>();boolean manifest=false;
            try(ZipFile zip=new ZipFile(f)){
                if(zip.size()>50000 || zip.size()<3)throw new UpdateFlow.Problem("integrity");
                Enumeration<? extends ZipEntry> it=zip.entries();
                while(it.hasMoreElements()){
                    ZipEntry z=it.nextElement();String n=z.getName();
                    if("AndroidManifest.xml".equals(n)){
                        if(manifest||z.getSize()<=0||z.getSize()>(4L<<20))throw new UpdateFlow.Problem("integrity");
                        manifest=true;
                    }
                    if(n.equals("lib/arm64-v8a/libgodot_android.so")||n.equals("lib/x86_64/libgodot_android.so")){
                        if(z.getSize()<65536||z.getSize()>(384L<<20)||!natives.add(n))throw new UpdateFlow.Problem("integrity");
                    }
                }
            }catch(java.util.zip.ZipException e){throw new UpdateFlow.Problem("integrity");}
            if(!manifest || !UpdatePolicy.compatibleAbi(Arrays.asList(Build.SUPPORTED_ABIS),natives))throw new UpdateFlow.Problem("incompatible");
            PackageInfo ours=pm.getPackageInfo(UpdatePolicy.PKG,flags()),other=pm.getPackageArchiveInfo(f.getAbsolutePath(),flags());
            if(other==null || !UpdatePolicy.PKG.equals(other.packageName) || !UpdatePolicy.PKG.equals(ours.packageName)
                || !o.version.equals(other.versionName) || !UpdatePolicy.newer(other.versionName,ours.versionName)
                || !UpdatePolicy.acceptCodes(code(other),code(ours),o.code)
                || other.applicationInfo==null || other.applicationInfo.minSdkVersion>Build.VERSION.SDK_INT
                || (other.applicationInfo.flags & ApplicationInfo.FLAG_DEBUGGABLE)!=0)
                    throw new UpdateFlow.Problem("incompatible");
            if(!UpdatePolicy.sameSigners(signers(ours),signers(other)))throw new UpdateFlow.Problem("integrity");
        }
        public boolean allowed(){try{return Build.VERSION.SDK_INT<26 || pm.canRequestPackageInstalls();}
            catch(RuntimeException e){return false;}}
        private Activity active()throws UpdateFlow.Problem{
            Activity a=screen.get();if(a==null||a.isFinishing()||a.isDestroyed())throw new UpdateFlow.Problem("install");return a;
        }
        @SuppressWarnings("deprecation") private ComponentName systemTarget(Intent intent,boolean installer)throws Exception {
            List<ResolveInfo> matches=pm.queryIntentActivities(intent,PackageManager.MATCH_DEFAULT_ONLY|PackageManager.MATCH_SYSTEM_ONLY);
            for(ResolveInfo r:matches){
                ActivityInfo a=r.activityInfo;
                if(a==null||a.applicationInfo==null || !a.exported || !a.enabled || !a.applicationInfo.enabled
                  || (a.applicationInfo.flags&(ApplicationInfo.FLAG_SYSTEM|ApplicationInfo.FLAG_UPDATED_SYSTEM_APP))==0)continue;
                if(installer && pm.checkPermission("android.permission.INSTALL_PACKAGES",a.packageName)!=PackageManager.PERMISSION_GRANTED)continue;
                return new ComponentName(a.packageName,a.name);
            }
            return null;
        }
        public void permission()throws Exception{
            if(Build.VERSION.SDK_INT<26)return;
            final Activity a=active();Intent i=new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+UpdatePolicy.PKG));
            ComponentName dest=systemTarget(i,false);if(dest==null)throw new UpdateFlow.Problem("install");i.setComponent(dest);
            a.runOnUiThread(()->{
                try{
                    UpdateFlow f=flow;if(f==null||!f.mayAskPermission()||a!=screen.get()||a.isFinishing()||a.isDestroyed())return;
                    a.startActivity(i);
                }catch(RuntimeException e){if(flow!=null)flow.permissionFailed();}
            });
        }
        @SuppressWarnings("deprecation") public void install(File f,UpdateFlow.Offer o)throws Exception{
            final Activity a=active();final String authority=UpdatePolicy.PKG+".fileprovider";
            ProviderInfo own=pm.resolveContentProvider(authority,PackageManager.GET_META_DATA);
            if(own==null||!UpdatePolicy.PKG.equals(own.packageName)||own.exported||!own.grantUriPermissions||
                !"androidx.core.content.FileProvider".equals(own.name))throw new UpdateFlow.Problem("install");
            // AndroidX is already bundled by stock Godot. Do not copy it or widen its paths.
            Class<?> provider=Class.forName("androidx.core.content.FileProvider");
            Uri uri=(Uri)provider.getMethod("getUriForFile",Context.class,String.class,File.class).invoke(null,ctx,authority,f);
            if(uri==null||!"content".equals(uri.getScheme())||!authority.equals(uri.getAuthority()))throw new UpdateFlow.Problem("install");
            final String mime="application/vnd.android.package-archive";
            Intent chosen=null;
            for(String action:new String[]{Intent.ACTION_INSTALL_PACKAGE,Intent.ACTION_VIEW}){
                Intent i=new Intent(action).setDataAndType(uri,mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                i.setClipData(ClipData.newRawUri("APK",uri));
                ComponentName dest=systemTarget(i,true);
                if(dest!=null){i.setComponent(dest);chosen=i;break;}
            }
            if(chosen==null)throw new UpdateFlow.Problem("install");final Intent installer=chosen;
            FutureTask<Boolean> task=new FutureTask<>(()->{
                if(flow==null||!flow.mayLaunch()||a!=screen.get()||a.isDestroyed()||a.isFinishing()||!allowed())return false;
                a.startActivity(installer);return true;
            });
            if(Looper.myLooper()==Looper.getMainLooper())task.run();else a.runOnUiThread(task);
            try{if(!task.get(5,TimeUnit.SECONDS))throw new UpdateFlow.Problem("install");}
            finally{task.cancel(false);}
        }
    }
}
