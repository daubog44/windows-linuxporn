# Genera gli sfondi astratti di iso/assets/windows/wallpapers (statici, 3840x2160, originali: nessuna immagine di terzi).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File scripts/make-wallpapers.ps1 [-Only nome,nome]
param([string[]]$Only)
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
    Save(path, px, W, H);
  }
  static void Save(string path, byte[] px, int W, int H) {
    using (var bmp = new Bitmap(W, H, PixelFormat.Format32bppRgb)) {
      var bd = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb); Marshal.Copy(px, 0, bd.Scan0, px.Length); bmp.UnlockBits(bd);
      var e = new EncoderParameters(1); e.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 90L);
      bmp.Save(path, ImageCodecInfo.GetImageEncoders().First(z => z.MimeType == "image/jpeg"), e);
    }
  }
  // rumore continuo (value noise) e la sua somma su piu' scale
  static double Hash(int x, int y) { uint h = (uint)x * 374761393u + (uint)y * 668265263u; h = (h ^ (h >> 13)) * 1274126177u; return ((h ^ (h >> 16)) & 0xffffff) / 16777216.0; }
  static double Noise(double x, double y) {
    int i = (int)Math.Floor(x), j = (int)Math.Floor(y); double u = x - i, v = y - j; u = u * u * u * (u * (u * 6 - 15) + 10); v = v * v * v * (v * (v * 6 - 15) + 10);
    double a = Hash(i, j), b = Hash(i + 1, j), c = Hash(i, j + 1), d = Hash(i + 1, j + 1); return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
  }
  static double Fbm(double x, double y, int oct) { double s = 0, a = 0.5; for (int i = 0; i < oct; i++) { s += a * Noise(x, y); x = x * 2.03 + 17.1; y = y * 2.03 + 9.7; a *= 0.5; } return s; }
  static double[] Ramp(double[][] c, double t) { t = Math.Max(0, Math.Min(0.9999, t)) * (c.Length - 1); int i = (int)t; t -= i; return new[] { c[i][0] + (c[i + 1][0] - c[i][0]) * t, c[i][1] + (c[i + 1][1] - c[i][1]) * t, c[i][2] + (c[i + 1][2] - c[i][2]) * t }; }
  static void Add(double[] c, double[] k, double a) { for (int i = 0; i < 3; i++) c[i] += (k[i] - c[i]) * Math.Max(0, Math.Min(1, a)); }
  // kind: seta (pieghe morbide), monti (creste nella foschia), aurora, curve (linee di livello)
  public static void Scene(string path, string kind, string[] colors, int seed, bool stars) {
    const int W = 3840, H = 2160; var k = colors.Select(C).ToArray(); var px = new byte[W * H * 4]; double sx = seed * 13.7;
    var ridge = new double[7][]; if (kind == "monti") for (int r = 0; r < 7; r++) { ridge[r] = new double[W]; for (int x = 0; x < W; x++) { double q = x / (double)H; ridge[r][x] = 0.36 + r * 0.095 - (0.34 - r * 0.026) * (Fbm(q * (0.9 + r * 0.42) + sx + r * 31, r * 7.3, 7) - 0.32); } }
    Parallel.For(0, H, y => {
      uint n = (uint)(seed * 7919 + y * 104729 + 1); double v = y / (double)H; const double P = 1.0 / H;
      for (int x = 0; x < W; x++) {
        double u = x * P; double[] c; double star = 1;
        if (kind == "seta") {
          double a = Fbm(u * 0.9 + sx, v * 0.9, 3), b = Fbm(u * 0.9 + 5.2, v * 0.9 + sx, 3), q = Fbm(u * 0.8 + 2.6 * a, v * 0.8 + 2.6 * b, 4);
          c = Ramp(k, S(0.36, 0.9, q)); double fold = Math.Abs(Math.Sin(q * 21 + a * 5)); Add(c, k[k.Length - 1], Math.Pow(1 - fold, 9) * 0.2 * S(0.4, 0.7, q)); Add(c, k[0], S(0.25, 1.25, v + 0.25 * a) * 0.55); star = 1 - S(0.3, 0.5, q);
        } else if (kind == "monti") {
          c = Ramp(new[] { k[0], k[1], k[2] }, S(0, 0.62, v)); double dx = u - 1.28, dy = v - 0.17, d = Math.Sqrt(dx * dx + dy * dy);
          Add(c, k[3], Math.Exp(-d * 5.5) * 0.4); Add(c, k[3], 0.92 * (1 - S(0.0835, 0.0845, d))); star = 1 - S(0.1, 0.45, v);
          for (int r = 0; r < 7; r++) { double e = v - ridge[r][x]; if (e <= 0) continue; double t = r / 6.0; var m = Ramp(new[] { k[2], k[4], k[0] }, 0.25 + 0.75 * t); Add(c, m, S(0, 0.0012, e)); Add(c, k[2], 0.34 * (1 - t) * S(0, 0.22, e)); star = 0; }
        } else if (kind == "aurora") {
          c = Ramp(new[] { k[0], k[1] }, v); star = 1;
          for (int r = 0; r < 3; r++) {
            double w = Fbm(u * 1.1 + sx + r * 9, r * 3.1, 4), foot = 0.5 + r * 0.1 + 0.42 * (w - 0.47), up = foot - v; if (up < -0.03) continue;
            double ray = 0.45 + 0.9 * Noise(u * 26 + w * 10 + r * 50, v * 0.7) * Noise(u * 7 + r * 11, 2.5), g = S(-0.03, 0.015, up) * Math.Exp(-Math.Max(0, up) * (4.2 + r)) * ray * (0.95 - r * 0.18);
            Add(c, Ramp(new[] { k[2], k[3], k[4] }, S(0, 0.42, up)), g);
          }
          double hill = 0.9 - 0.12 * (Fbm(u * 1.6 + sx, 4.4, 7) - 0.4); if (v > hill) { Add(c, k[0], S(0, 0.0015, v - hill) * 0.94); star = 0; }
        } else {
          double q = Fbm(u * 1.15 + sx, v * 1.15, 4) + 0.25 * Noise(u * 0.7, v * 0.7 + sx), z = q * 26, line = Math.Abs(z - Math.Floor(z + 0.5));
          double slope = Math.Max(0.02, Math.Abs(Fbm((u + 0.002) * 1.15 + sx, v * 1.15, 4) - Fbm(u * 1.15 + sx, v * 1.15, 4)) * 26 / 4.3 + 0.012); bool major = ((int)Math.Floor(z + 0.5)) % 5 == 0;
          c = Ramp(new[] { k[0], k[1] }, S(0.25, 0.8, q)); Add(c, Ramp(new[] { k[2], k[3] }, S(0.3, 0.75, q)), (1 - S(slope * 0.5, slope * 1.7, line)) * (major ? 0.75 : 0.26)); star = 0;
        }
        if (stars && star > 0) { int cx = x / 26, cy = y / 26; double h = Hash(cx + seed, cy); if (h > 0.955) { double ox = Hash(cx, cy + 7) * 18 + 4, oy = Hash(cx + 9, cy) * 18 + 4, dd = (x - cx * 26 - ox) * (x - cx * 26 - ox) + (y - cy * 26 - oy) * (y - cy * 26 - oy), sz = 0.7 + 60 * (h - 0.955); double g = Math.Exp(-dd / sz) * star * 0.8; for (int i = 0; i < 3; i++) c[i] += (245 - c[i]) * g; } }
        n ^= n << 13; n ^= n >> 17; n ^= n << 5; double dz = (n & 0xffff) / 65536.0 - 0.5; int o = (y * W + x) * 4;
        for (int i = 0; i < 3; i++) px[o + 2 - i] = (byte)Math.Max(0, Math.Min(255, c[i] + dz * 1.6 + 0.5));
        px[o + 3] = 255;
      }
    });
    Save(path, px, W, H);
  }
}
'@
$out = Join-Path (Split-Path $PSScriptRoot) 'iso\assets\windows\wallpapers'
$null = New-Item -ItemType Directory -Force $out
$walls = [ordered]@{
  'onde-petrolio' = { [Wall]::Make($args[0], '#070b11', '#0d1b24', @('#0f5e63', '#123f63', '#14827a'), 0.62, 3.1, 2) }
  'vetro-liquido' = { [Wall]::Make($args[0], '#0a1022', '#1b2350', @('#2f6fd6', '#6a4fd0', '#2bb3c9', '#8a5fd8'), 0.7, 2.4, 5) }
  'grafite'       = { [Wall]::Make($args[0], '#0b0b0c', '#1b1b1d', @('#3a3a3d', '#2a2a2d', '#4a4a4e'), 0.5, 2.7, 9) }
  'notte-viola'   = { [Wall]::Make($args[0], '#10111a', '#1d1b33', @('#3b4a8a', '#5a3f86', '#27466f'), 0.6, 3.6, 12) }
  'nebbia-chiara' = { [Wall]::Make($args[0], '#eef3f6', '#d3e0e6', @('#a9d5d3', '#b7cbe6', '#cfe6e2'), 0.75, 2.9, 3) }
  # v43. Colori delle tavolozze Catppuccin e Rose' Pine (MIT)
  'mocha-malva'      = { [Wall]::Scene($args[0], 'seta', @('#11111b', '#1e1e2e', '#45366b', '#8a6bc9', '#cba6f7'), 4, $false) }
  'macchiato-monti'  = { [Wall]::Scene($args[0], 'monti', @('#181926', '#363a5c', '#7d85bd', '#f5bde6', '#3b4163'), 7, $true) }
  'rosa-pino'        = { [Wall]::Scene($args[0], 'monti', @('#16141f', '#3b2f4d', '#a86f80', '#f6c177', '#31465a'), 11, $true) }
  'aurora'           = { [Wall]::Scene($args[0], 'aurora', @('#050812', '#0d1a33', '#5eead4', '#34a0a4', '#8b5cf6'), 3, $true) }
  'brace'            = { [Wall]::Scene($args[0], 'seta', @('#0f0908', '#2a120d', '#7c2412', '#e0621f', '#ffc069'), 8, $false) }
  'nebulosa'         = { [Wall]::Scene($args[0], 'seta', @('#070612', '#141038', '#4b1f7a', '#c0398f', '#ffb3d1'), 15, $true) }
  'laguna'           = { [Wall]::Scene($args[0], 'seta', @('#041016', '#06283a', '#0b6e85', '#1fc8c0', '#b8fff0'), 21, $false) }
  'curve-petrolio'   = { [Wall]::Scene($args[0], 'curve', @('#070c12', '#0c1d26', '#1d7f86', '#2dd4bf'), 6, $false) }
  'curve-malva'      = { [Wall]::Scene($args[0], 'curve', @('#14121f', '#211d35', '#6c5bb0', '#f5c2e7'), 13, $false) }
}
foreach ($n in $walls.Keys) { if (-not $Only -or $n -in ($Only -split ',')) { & $walls[$n] "$out\$n.jpg" } }
Get-ChildItem $out | Select-Object Name, Length
