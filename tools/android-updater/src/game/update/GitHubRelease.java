package game.update;

import org.json.JSONArray;
import org.json.JSONObject;
import android.os.SystemClock;
import java.io.*;
import java.net.*;
import javax.net.ssl.HttpsURLConnection;
import java.nio.charset.StandardCharsets;

/** GET only. Unauthenticated. Fixed repository + exact stable APK; generic HTTP/download URLs are not accepted. */
final class GitHubRelease {
    private static String text(JSONObject obj,String key)throws Exception {
        Object v=obj.get(key);if(!(v instanceof String))throw new IOException();return (String)v;
    }
    private static long integer(JSONObject obj,String key)throws Exception {
        Object n=obj.get(key);if(!(n instanceof Integer)&&!(n instanceof Long))throw new IOException();return ((Number)n).longValue();
    }
    static UpdateFlow.Offer parse(String json,String installed,long installedCode)throws Exception {
        JSONObject r=new JSONObject(json);
        if(!Boolean.FALSE.equals(r.get("draft")) || !Boolean.FALSE.equals(r.get("prerelease")))return null;
        String tag=text(r,"tag_name");if(!tag.startsWith("v"))return null;
        String ver=tag.substring(1);if(!UpdatePolicy.newer(ver,installed))return null;
        if(!text(r,"html_url").equals(UpdatePolicy.ORIGIN+"/releases/tag/"+tag))return null;
        String body=text(r,"body");long code=UpdatePolicy.tagCode(body);
        if(!UpdatePolicy.acceptCodes(code,installedCode,code))return null;
        String file=UpdatePolicy.file(ver),digest="";long size=0;boolean apk=false,sum=false;
        JSONArray list=r.getJSONArray("assets");if(list.length()>128)return null;
        for(int i=0;i<list.length();i++){
            JSONObject a=list.getJSONObject(i);String name=text(a,"name");
            if(!name.equals(file)&&!name.equals(UpdatePolicy.SUM))continue;
            if(!"uploaded".equals(text(a,"state"))||!UpdatePolicy.apiAssetUrl(text(a,"browser_download_url"),ver,name))return null;
            long bytes=integer(a,"size");
            if(name.equals(file)){
                if(apk||!UpdatePolicy.size(bytes))return null;apk=true;size=bytes;
                if(a.has("digest")&&!a.isNull("digest")){
                    digest=UpdatePolicy.assetDigest(text(a,"digest"));if(digest.isEmpty())return null;
                }
            }else{
                if(sum || bytes<=0 || bytes>UpdatePolicy.MAX_SUM)return null;sum=true;
            }
        }
        if(!apk || (digest.isEmpty()&&!sum))return null;
        return new UpdateFlow.Offer(ver,code,UpdatePolicy.notes(body),size,digest,sum);
    }
    static UpdateFlow.Offer latest(String installed,long code,UpdateFlow.Token t)throws Exception {
        try(InputStream s=open(UpdatePolicy.API,false,UpdatePolicy.MAX_JSON,-1,t,8000)){
            return parse(small(s,UpdatePolicy.MAX_JSON,t),installed,code);
        }
    }
    static String checksum(UpdateFlow.Offer o,UpdateFlow.Token t)throws Exception {
        try(InputStream s=open(UpdatePolicy.ORIGIN+"/releases/download/v"+o.version+"/"+UpdatePolicy.SUM,true,UpdatePolicy.MAX_SUM,-1,t,10000)){
            return UpdatePolicy.sum(small(s,UpdatePolicy.MAX_SUM,t),UpdatePolicy.file(o.version));
        }
    }
    static InputStream apk(UpdateFlow.Offer o,UpdateFlow.Token t)throws Exception {
        return open(UpdatePolicy.ORIGIN+"/releases/download/v"+o.version+"/"+UpdatePolicy.file(o.version),true,o.bytes,o.bytes,t,900000);
    }
    private static String small(InputStream s,int limit,UpdateFlow.Token t)throws Exception{
        ByteArrayOutputStream data=new ByteArrayOutputStream();byte[] b=new byte[4096];
        for(int n;(n=s.read(b))!=-1;){t.check();if(data.size()+n>limit)throw new IOException();data.write(b,0,n);}
        return new String(data.toByteArray(),StandardCharsets.UTF_8);
    }
    private static InputStream open(String initial,boolean asset,long limit,long exact,UpdateFlow.Token token,int deadline)throws Exception {
        String address=initial;long end=SystemClock.elapsedRealtime()+deadline;
        for(int hop=0;hop<=1;hop++){
            token.check();
            final HttpsURLConnection cn=(HttpsURLConnection)new URL(address).openConnection();
            boolean keep=false;
            try {
                cn.setInstanceFollowRedirects(false);cn.setUseCaches(false);
                cn.setConnectTimeout(4000);cn.setReadTimeout(asset?12000:4500);
                cn.setRequestProperty("User-Agent","Falling-Pickaxe-Updater");
                cn.setRequestProperty("Accept",asset?"application/octet-stream":"application/vnd.github+json");
                cn.setRequestProperty("Accept-Encoding","identity");cn.setRequestProperty("Cache-Control","no-cache");
                token.hook(cn::disconnect);int status=cn.getResponseCode();token.check();
                if(status==301||status==302||status==303||status==307||status==308){
                    String next=cn.getHeaderField("Location");
                    if(!asset||hop!=0||!UpdatePolicy.cdn(next))throw new IOException();
                    address=next;continue;
                }
                if(status!=200)throw new IOException();
                String enc=cn.getContentEncoding();if(enc!=null&&!"identity".equalsIgnoreCase(enc))throw new IOException();
                long length=cn.getContentLengthLong();
                if(length>limit || (exact>=0&&length>=0&&length!=exact))throw new UpdateFlow.Problem("integrity");
                final InputStream src=cn.getInputStream();keep=true;
                return new FilterInputStream(src){
                    long seen;
                    private void before()throws IOException{token.check();if(SystemClock.elapsedRealtime()>end)throw new IOException();}
                    private void count(int n)throws IOException{if(n>0 && (seen+=n)>limit)throw new UpdateFlow.Problem("integrity");}
                    @Override public int read(byte[] b,int off,int len)throws IOException{before();int n=in.read(b,off,len);count(n);return n;}
                    @Override public int read()throws IOException{before();int b=in.read();count(b>=0?1:0);return b;}
                    @Override public void close()throws IOException{try{super.close();}finally{cn.disconnect();token.unhook();}}
                };
            }finally{if(!keep){cn.disconnect();token.unhook();}}
        }
        throw new IOException();
    }
}
