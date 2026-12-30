package game.update;

import java.net.URI;
import java.util.Arrays;
import java.util.Collection;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Pure release rules. No IO, no Android dependency. A mismatch always fails closed. */
final class UpdatePolicy {
    static final String PKG = "com.hurdeeh.fallingpickaxe.prototype";
    static final String ORIGIN = "https://github.com/xurdeeh/falling-pickaxe";
    static final String API = "https://api.github.com/repos/xurdeeh/falling-pickaxe/releases/latest";
    static final long MIN_APK = 1L << 20, MAX_APK = 256L << 20;
    static final int MAX_JSON = 256 << 10, MAX_SUM = 32 << 10;
    static final String SUM = "SHA256SUMS.txt";
    static final Pattern VERSION = Pattern.compile("(?:0|[1-9][0-9]{0,5})(?:\\.(?:0|[1-9][0-9]{0,5})){2}");
    private static final String MARK = "<!-- falling-pickaxe-version-code:";
    private static final Pattern CODE = Pattern.compile("(?m)^<!-- falling-pickaxe-version-code:([1-9][0-9]{0,9}) -->\\r?$");
    private static final Pattern HASH = Pattern.compile("[a-fA-F0-9]{64}");
    private UpdatePolicy() {}

    static boolean newer(String a, String b) {
        if (a == null || b == null || !VERSION.matcher(a).matches() || !VERSION.matcher(b).matches()) return false;
        String[] x = a.split("\\."), y = b.split("\\.");
        for (int i=0;i<3;i++) {
            int m=Integer.parseInt(x[i]), n=Integer.parseInt(y[i]); if(m != n) return m > n;
        }
        return false;
    }
    static long tagCode(String body) {
        if (body == null || body.indexOf(MARK) < 0 || body.indexOf(MARK) != body.lastIndexOf(MARK)) return -1;
        Matcher m = CODE.matcher(body); if (!m.find()) return -1;
        long c = Long.parseLong(m.group(1)); return c <= 2100000000L ? c : -1;
    }
    static boolean acceptCodes(long actual,long installed,long published) {
        return installed > 0 && published <= 2100000000L && actual == published && actual > installed;
    }
    static boolean size(long n) { return n >= MIN_APK && n <= MAX_APK; }
    static String file(String v) { return "Falling-Pickaxe-" + v + "-release.apk"; }
    static boolean apiAssetUrl(String s,String v,String name) {
        return v != null && VERSION.matcher(v).matches() && (SUM.equals(name) || file(v).equals(name))
            && (ORIGIN + "/releases/download/v" + v + "/" + name).equals(s);
    }
    static boolean cdn(String s) {
        if(s == null || s.length() > 8192 || !s.startsWith("https://") || s.indexOf('\\') >= 0) return false;
        try {
            URI u = new URI(s);
            String h = u.getHost(), p = u.getRawPath();
            return ("release-assets.githubusercontent.com".equals(h) || "objects.githubusercontent.com".equals(h))
                && u.getRawUserInfo() == null && (u.getPort() == -1 || u.getPort() == 443)
                && u.getFragment() == null && p.matches("/github-production-release-asset/[1-9][0-9]*/[a-zA-Z0-9_-][a-zA-Z0-9._-]{1,180}")
                && !p.contains("..");
        } catch(Exception e) { return false; }
    }
    static String assetDigest(String d) {
        if(d == null || !d.startsWith("sha256:")) return "";
        String h=d.substring(7); return HASH.matcher(h).matches()?h.toLowerCase(Locale.ROOT):"";
    }
    static String sum(String contents,String file) {
        if(contents == null || contents.length() > MAX_SUM) return "";
        String result="";
        for(String line:contents.split("\r?\n")) {
            int i=line.indexOf("  "), j=line.indexOf(" *");
            int sep=i<0?j:(j<0?i:Math.min(i,j)); if(sep < 0) continue;
            if(!line.substring(sep+2).equals(file)) continue;
            String h=line.substring(0,sep);
            if(!HASH.matcher(h).matches() || !result.isEmpty()) return "";
            result=h.toLowerCase(Locale.ROOT);
        }
        return result;
    }
    static String notes(String body) {
        if(body == null) return "";
        String out = body.replaceAll("(?s)<!--.*?(?:-->|$)", "")
            .replaceAll("[\\p{Cf}\\p{Cc}&&[^\\n]]", "").trim();
        if(out.length()>450) out=out.substring(0,450).trim();
        return out;
    }
    static boolean sameSigners(byte[][] installed, byte[][] archive) {
        if(installed==null || archive==null || installed.length==0 || installed.length!=archive.length) return false;
        boolean[] found=new boolean[archive.length];
        for(byte[] signer:installed) {
            if(signer==null || signer.length==0) return false; boolean ok=false;
            for(int i=0;i<archive.length;i++) if(!found[i] && Arrays.equals(signer,archive[i])) { found[i]=true; ok=true; break; }
            if(!ok) return false;
        }
        return true;
    }
    static boolean compatibleAbi(Collection<String> deviceAbis, Collection<String> names) {
        for(String a:deviceAbis) if(("arm64-v8a".equals(a) || "x86_64".equals(a))
            && names.contains("lib/"+a+"/libgodot_android.so")) return true;
        return false;
    }
}
