using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class CollectionCube {
    sealed class Pixels {
        public readonly int W,H;
        public readonly byte[] Data;
        public Pixels(Bitmap src, Rectangle rect) {
            W=rect.Width; H=rect.Height;
            using(Bitmap b=src.Clone(rect,PixelFormat.Format32bppArgb)){
                var bits=b.LockBits(new Rectangle(0,0,W,H),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
                Data=new byte[W*H*4]; for(int y=0;y<H;y++) Marshal.Copy(IntPtr.Add(bits.Scan0,y*bits.Stride),Data,y*W*4,W*4);
                b.UnlockBits(bits);
            }
        }
        public void Sample(double u,double v, out double b,out double g,out double r) {
            u=Math.Clamp(u,0,1); v=Math.Clamp(v,0,1);
            double x=u*(W-1),y=v*(H-1);
            int i=(int)x,j=(int)y,i1=Math.Min(i+1,W-1),j1=Math.Min(j+1,H-1);
            double k=x-i,l=y-j; int p=(j*W+i)*4,q=(j*W+i1)*4,s=(j1*W+i)*4,t=(j1*W+i1)*4;
            b=(Data[p]*(1-k)+Data[q]*k)*(1-l)+(Data[s]*(1-k)+Data[t]*k)*l;
            g=(Data[p+1]*(1-k)+Data[q+1]*k)*(1-l)+(Data[s+1]*(1-k)+Data[t+1]*k)*l;
            r=(Data[p+2]*(1-k)+Data[q+2]*k)*(1-l)+(Data[s+2]*(1-k)+Data[t+2]*k)*l;
        }
    }
    static bool Face(double x,double y,out int face,out double u,out double v) {
        double dy=(y-2)/115.0,dx=(x-232)/230.0;
        u=(dy+dx)*0.5;v=(dy-dx)*0.5;face=0;
        if(u>=0&&u<=1&&v>=0&&v<=1)return true;
        if(x<232){u=(x-2)/230.0;v=(y-117-u*115)/230;face=1;}
        else{u=(x-232)/230.0;v=(y-232+u*115)/230;face=2;}
        return u>=0&&u<=1&&v>=0&&v<=1;
    }
    public static Bitmap Render(Bitmap src,Rectangle crop,Bitmap old,bool preserveTop) {
        const int n=464;var input=new Pixels(src,crop);var prior=new Pixels(old,new Rectangle(0,0,old.Width,old.Height));
        var dst=new Bitmap(n,n,PixelFormat.Format32bppArgb);var rgba=new byte[n*n*4];var gain=new double[]{1.045,.93,.73};
        for(int y=0;y<n;y++) for(int x=0;x<n;x++){
            double b=0,g=0,r=0;int samples=0;
            for(int sy=0;sy<2;sy++)for(int sx=0;sx<2;sx++){
                int face;double u,v;if(!Face(x+(sx+.5)/2,y+(sy+.5)/2,out face,out u,out v))continue;
                double cb,cg,cr;double shade=gain[face];
                if(face==0 && preserveTop){
                    double uu=.018+.964*u,vv=.018+.964*v;
                    double ox=(58+57.5*(uu-vv))/115.0,oy=(.5+28.75*(uu+vv))/115.0;
                    prior.Sample(ox,oy,out cb,out cg,out cr);shade=1;
                }else{input.Sample(u,v,out cb,out cg,out cr);}
                b+=Math.Min(255,cb*shade);g+=Math.Min(255,cg*shade);r+=Math.Min(255,cr*shade);samples++;
            }
            if(samples==0)continue;int i=(y*n+x)*4;
            rgba[i]=(byte)Math.Round(b/samples);rgba[i+1]=(byte)Math.Round(g/samples);rgba[i+2]=(byte)Math.Round(r/samples);rgba[i+3]=(byte)Math.Round(samples*255.0/4);
        }
        var bits=dst.LockBits(new Rectangle(0,0,n,n),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);
        for(int y=0;y<n;y++)Marshal.Copy(rgba,y*n*4,IntPtr.Add(bits.Scan0,y*bits.Stride),n*4);
        dst.UnlockBits(bits);return dst;
    }
}