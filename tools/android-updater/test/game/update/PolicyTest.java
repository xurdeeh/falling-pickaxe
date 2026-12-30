package game.update;

import java.util.Arrays;

public final class PolicyTest {
    static int checks;
    static void t(boolean condition) { ++checks; if (!condition) throw new AssertionError("case " + checks); }
    static final String V = "0.5.29", TAG = "v" + V;
    static final String FILE = "Falling-Pickaxe-" + V + "-release.apk";
    static final String URL = "https://github.com/xurdeeh/falling-pickaxe/releases/download/" + TAG + "/" + FILE;
    static final String CDN = "https://release-assets.githubusercontent.com/github-production-release-asset/431/f0e8-117b?sig=example";
    static final String DIGEST = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
    public static void main(String[] args) throws Exception {
        t(UpdatePolicy.newer(V,"0.5.28")); t(!UpdatePolicy.newer(V,V));
        t(UpdatePolicy.newer("1.0.0","0.98.999")); t(UpdatePolicy.newer("0.10.0","0.9.9"));
        for(String bad:Arrays.asList("v0.5.30","00.5.30","0.05.30","0.5.030","0.5.30-pre","0.5.30+dev","0.5"," 0.5.30","0.5.30\n","0.5.99999999999","-1.0.0"))
            t(!UpdatePolicy.newer(bad,"0.5.28"));
        t(UpdatePolicy.tagCode("notes\n<!-- falling-pickaxe-version-code:37 -->") == 37);
        t(UpdatePolicy.tagCode("<!-- falling-pickaxe-version-code:37 -->\n<!-- falling-pickaxe-version-code:38 -->") == -1);
        t(UpdatePolicy.tagCode("<!-- falling-pickaxe-version-code:037 -->") == -1);
        t(UpdatePolicy.tagCode("Release 37") == -1);
        t(UpdatePolicy.tagCode("<!-- falling-pickaxe-version-code:9999999999 -->") == -1);
        t(UpdatePolicy.apiAssetUrl(URL,V,FILE)); t(!UpdatePolicy.apiAssetUrl(URL.toLowerCase(),V,FILE));
        t(!UpdatePolicy.apiAssetUrl(URL+"?guest=1",V,FILE));
        t(UpdatePolicy.cdn(CDN)); t(UpdatePolicy.cdn(CDN.replace("release-assets.","objects.")));
        for(String bad:Arrays.asList(URL, "http://release-assets.githubusercontent.com/github-production-release-asset/1/x",
          CDN.replace("release-assets.","fake."),CDN.replace(".com/",".com.evil.test/"), CDN+"#k",
          CDN.replace(".com/",".com:88/"), CDN.replace("https://","https://u@"), CDN.replace("/431/","/../"),
          CDN.replace("/431/","/%2e%2e/"), CDN.replace("release-asset/","untrusted-asset/"),
          CDN.replace("https://","HTTPS://"),"https://github.com.evil.test/file",
          "https://github.com@evil.test/.apk", "https://release-assets.githubusercontent.com\\@evil.test/asset"))
            t(!UpdatePolicy.cdn(bad));
        t(UpdatePolicy.assetDigest("sha256:"+DIGEST).equals(DIGEST));
        t(UpdatePolicy.assetDigest("sha256:deadbeef").isEmpty());
        t(UpdatePolicy.sum(DIGEST+"  "+FILE+"\n",FILE).equals(DIGEST));
        t(UpdatePolicy.sum(DIGEST+" *"+FILE+"\r\n",FILE).equals(DIGEST));
        t(UpdatePolicy.sum(DIGEST+"  "+FILE+"\n"+DIGEST+"  "+FILE+"\n",FILE).isEmpty());
        t(UpdatePolicy.sum(DIGEST+"  evil/"+FILE+"\n",FILE).isEmpty());
        t(UpdatePolicy.sum(DIGEST+"  another.apk\n",FILE).isEmpty());
        t(UpdatePolicy.sum("bad  "+FILE+"\n"+DIGEST+"  "+FILE+"\n",FILE).isEmpty());
        t(UpdatePolicy.size(83390507L)); t(!UpdatePolicy.size(1000)); t(!UpdatePolicy.size(400_000_000L));
        t(UpdatePolicy.acceptCodes(37,36,37)); t(!UpdatePolicy.acceptCodes(37,36,38));
        t(!UpdatePolicy.acceptCodes(36,36,36)); t(!UpdatePolicy.acceptCodes(35,36,35));
        t(UpdatePolicy.notes("\u202EВажное\n<!-- falling-pickaxe-version-code:37 -->").equals("Важное"));
        t(UpdatePolicy.sameSigners(new byte[][]{{1,2},{3}}, new byte[][]{{3},{1,2}}));
        t(!UpdatePolicy.sameSigners(new byte[][]{{1,2},{3}}, new byte[][]{{1,2},{1,2}}));
        t(!UpdatePolicy.sameSigners(new byte[][]{{1}},new byte[][]{{2}}));
        t(!UpdatePolicy.sameSigners(new byte[0][],new byte[0][]));
        t(UpdatePolicy.compatibleAbi(Arrays.asList("x86_64"),Arrays.asList("lib/arm64-v8a/libgodot_android.so","lib/x86_64/libgodot_android.so")));
        t(!UpdatePolicy.compatibleAbi(Arrays.asList("x86_64"),Arrays.asList("lib/arm64-v8a/libgodot_android.so")));
        t(!UpdatePolicy.compatibleAbi(Arrays.asList("arm64-v8a"),Arrays.asList("lib/arm64-v8a/unrelated.so")));
        System.out.println("OK policy: "+checks+" checks");
    }
}
