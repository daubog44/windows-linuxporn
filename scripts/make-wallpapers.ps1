# Genera gli sfondi astratti di iso/assets/windows/wallpapers (statici, 3840x2160, originali: nessuna immagine di terzi).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File scripts/make-wallpapers.ps1
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.Linq; using System.Runtime.InteropServices; using System.Threading.Tasks;
public static class Wall {
  static double[] C(string h) { return new[] { 1, 3, 5 }.Select(i => (double)Convert.ToInt32(h.Substring(i, 2), 16)).ToArray(); }
  static double S(double a, double b, double x) { x = Math.Max(0, Math.Min(1, (x - a) / (b - a))); return x * x * (3 - 2 * x); }
  // sfondo in diagonale + nastri: ogni nastro ha un bordo netto illuminato e una coda morbida
  public static void Make(string path, string from, string to, string[] ribbons, double strength, double freq, int seed) {
    const int W = 3840, H = 2160; var a = C(from); var b = C(to); var r = ribbons.Select(C).ToArray(); var px = new byte[W * H * 4];
    Parallel.For(0, H, y => {
      uint n = (uint)(seed * 7919 + y * 104729 + 1); double v = y / (double)H;
      for (int x = 0; x < W; x++) {
        double u = x / (double)W, t = S(-0.1, 1.1, u * 0.45 + v * 0.55); var c = new double[3];
        for (int i = 0; i < 3; i++) c[i] = a[i] + (b[i] - a[i]) * t;
        for (int k = 0; k < r.Length; k++) {
          double ph = seed + k * 1.7, mid = 0.24 + k * 0.62 / r.Length + 0.13 * Math.Sin(u * freq + ph) + 0.05 * Math.Sin(u * freq * 2.3 + ph * 1.9);
          double d = v - mid, w = 0.26 + 0.1 * Math.Sin(u * 2.1 + ph);
          if (d < -0.004) continue;
          double body = Math.Exp(-Math.Max(0, d) / w * 3.0) * S(-0.004, 0.002, d) * strength * (0.45 + 0.55 * Math.Sin(Math.PI * Math.Min(1, u * 0.8 + 0.15 * k + 0.1)));
          double edge = Math.Exp(-Math.Abs(d) * 420) * 0.35 * strength;
          for (int i = 0; i < 3; i++) c[i] += (r[k][i] - c[i]) * Math.Max(0, body) + (255 - c[i]) * edge * 0.5;
        }
        n ^= n << 13; n ^= n >> 17; n ^= n << 5; double dz = (n & 0xffff) / 65536.0 - 0.5; int o = (y * W + x) * 4;
        for (int i = 0; i < 3; i++) px[o + 2 - i] = (byte)Math.Max(0, Math.Min(255, c[i] + dz * 1.6 + 0.5));
        px[o + 3] = 255;
      }
    });
    using (var bmp = new Bitmap(W, H, PixelFormat.Format32bppRgb)) {
      var bd = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb); Marshal.Copy(px, 0, bd.Scan0, px.Length); bmp.UnlockBits(bd);
      var e = new EncoderParameters(1); e.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 90L);
      bmp.Save(path, ImageCodecInfo.GetImageEncoders().First(z => z.MimeType == "image/jpeg"), e);
    }
  }
}
'@
$out = Join-Path (Split-Path $PSScriptRoot) 'iso\assets\windows\wallpapers'
$null = New-Item -ItemType Directory -Force $out
[Wall]::Make("$out\onde-petrolio.jpg", '#070b11', '#0d1b24', @('#0f5e63', '#123f63', '#14827a'), 0.62, 3.1, 2)
[Wall]::Make("$out\vetro-liquido.jpg", '#0a1022', '#1b2350', @('#2f6fd6', '#6a4fd0', '#2bb3c9', '#8a5fd8'), 0.7, 2.4, 5)
[Wall]::Make("$out\grafite.jpg", '#0b0b0c', '#1b1b1d', @('#3a3a3d', '#2a2a2d', '#4a4a4e'), 0.5, 2.7, 9)
[Wall]::Make("$out\notte-viola.jpg", '#10111a', '#1d1b33', @('#3b4a8a', '#5a3f86', '#27466f'), 0.6, 3.6, 12)
[Wall]::Make("$out\nebbia-chiara.jpg", '#eef3f6', '#d3e0e6', @('#a9d5d3', '#b7cbe6', '#cfe6e2'), 0.75, 2.9, 3)
Get-ChildItem $out | Select-Object Name, Length
