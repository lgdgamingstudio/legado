<#
  LEGADO - prepara uma sheet antes do recorte (ferramentas\recortar-sprites.ps1)
  Uso:  powershell -ExecutionPolicy Bypass -File ferramentas\preparar-sheet.ps1 -Receita receita.json

  A receita (JSON) diz o que montar:
  {
    "saida": "caminho\\_sheet.png",
    "empilhar": true,                  // true = pecas uma embaixo da outra; false = lado a lado
    "azul": true,                      // aura/poder roxo vira azul escuro
    "pecas": [
      { "arquivo": "sheet.jpg",
        "corte": [x, y, w, h],         // opcional: so esse pedaco da imagem
        "apagar": [[x, y, w, h], ...]  // opcional: pinta com a cor do fundo (legendas, linhas, numeros)
      }
    ]
  }
  Efeito solto (sem boneco, pra desenhar por cima no jogo):
  { "efeito": true, "saida": "x.png", "azul": true, "pecas": [{ "arquivo": "...", "corte": [...] }] }
  -> tira o fundo com transparencia suave e apaga as bordas cortadas aos poucos.
#>
param([Parameter(Mandatory = $true)][string]$Receita)
$ErrorActionPreference = 'Stop'

$code = @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class LegadoPrep {
  public static int[] Load(string path, out int w, out int h) {
    using (var src = new Bitmap(path)) {
      w = src.Width; h = src.Height;
      using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
        using (var g = Graphics.FromImage(bmp)) g.DrawImage(src, 0, 0, w, h);
        var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        var px = new int[w * h];
        for (int y = 0; y < h; y++) Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * w, w);
        bmp.UnlockBits(d);
        return px;
      }
    }
  }
  public static void Save(int[] px, int w, int h, string path) {
    using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
      var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
      for (int y = 0; y < h; y++) Marshal.Copy(px, y * w, IntPtr.Add(d.Scan0, y * d.Stride), w);
      bmp.UnlockBits(d);
      bmp.Save(path, ImageFormat.Png);
    }
  }
  public static int Fundo(int[] px, int w, int h) {
    long r = 0, g = 0, b = 0; int n = 0, cs = 12;
    int[,] c = { { 0, 0 }, { w - cs, 0 }, { 0, h - cs }, { w - cs, h - cs } };
    for (int k = 0; k < 4; k++) for (int dy = 0; dy < cs; dy++) for (int dx = 0; dx < cs; dx++) {
      int p = px[(c[k, 1] + dy) * w + c[k, 0] + dx]; r += (p >> 16) & 255; g += (p >> 8) & 255; b += p & 255; n++;
    }
    return unchecked((int)0xFF000000) | ((int)(r / n) << 16) | ((int)(g / n) << 8) | (int)(b / n);
  }
  public static void Pintar(int[] px, int w, int h, int x0, int y0, int rw, int rh, int cor) {
    for (int y = Math.Max(0, y0); y < Math.Min(h, y0 + rh); y++)
      for (int x = Math.Max(0, x0); x < Math.Min(w, x0 + rw); x++) px[y * w + x] = cor;
  }
  public static void TirarAmarelo(int[] px, int w, int h, int x0, int y0, int rw, int rh, int cor) {
    for (int y = Math.Max(0, y0); y < Math.Min(h, y0 + rh); y++)
      for (int x = Math.Max(0, x0); x < Math.Min(w, x0 + rw); x++) {
        int p = px[y * w + x], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
        if (r > 170 && g > 110 && r - b > 35) px[y * w + x] = cor;
      }
  }
  // sombra preta no chao (elipse lisa): espalha a partir do fundo por cinza/preto neutro
  // dentro da faixa [y0, y1]; para na sandalia (azulada) e na pele
  public static void TirarSombraEscura(int[] px, int w, int h, int y0, int y1, int cor) {
    int fr = (cor >> 16) & 255, fg = (cor >> 8) & 255, fb = cor & 255;
    Func<int, bool> fundo = i => {
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      if (Math.Abs(r - fr) + Math.Abs(g - fg) + Math.Abs(b - fb) < 40) return true;
      int mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b));
      return mx - mn <= 9 && mx <= fr + 10;
    };
    var vis = new bool[w * h]; var q = new int[w * h]; int qh = 0, qt = 0;
    for (int y = Math.Max(0, y0); y <= Math.Min(h - 1, y1); y++)
      foreach (int x in new[] { 0, w - 1 }) { int i = y * w + x; if (fundo(i)) { vis[i] = true; q[qt++] = i; } }
    for (int x = 0; x < w; x++) { int i = Math.Max(0, y0) * w + x; if (!vis[i] && fundo(i)) { vis[i] = true; q[qt++] = i; } }
    while (qh < qt) {
      int c = q[qh++], cx = c % w, cy = c / w;
      px[c] = cor;
      for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
        int nx = cx + ox, ny = cy + oy;
        if (nx < 0 || nx >= w || ny < y0 || ny > y1 || ny >= h) continue;
        int ni = ny * w + nx;
        if (!vis[ni] && fundo(ni)) { vis[ni] = true; q[qt++] = ni; }
      }
    }
  }
  public static int[] Cortar(int[] px, int w, int x0, int y0, int cw, int ch) {
    var o = new int[cw * ch];
    for (int y = 0; y < ch; y++) Array.Copy(px, (y0 + y) * w + x0, o, y * cw, cw);
    return o;
  }
  public static void Colar(int[] dst, int dw, int[] src, int sw, int sh, int ox, int oy) {
    for (int y = 0; y < sh; y++) Array.Copy(src, y * sw, dst, (oy + y) * dw + ox, sw);
  }

  // roxo/lilas (aura, poder) -> azul escuro; branco do nucleo do brilho fica
  public static void Azul(int[] px) {
    for (int i = 0; i < px.Length; i++) {
      int p = px[i], a = (p >> 24) & 255;
      double r = ((p >> 16) & 255) / 255.0, g = ((p >> 8) & 255) / 255.0, b = (p & 255) / 255.0;
      double mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b)), d = mx - mn;
      if (d < 0.06 || mx == 0) continue;
      double hue;
      if (mx == r) hue = 60 * (((g - b) / d) % 6); else if (mx == g) hue = 60 * ((b - r) / d + 2); else hue = 60 * ((r - g) / d + 4);
      if (hue < 0) hue += 360;
      if (hue < 245 || hue > 330) continue;
      double s = d / mx, v = mx;
      // quanto mais saturado, mais escuro e puxado pro azul-marinho
      double nh = 220, ns = Math.Min(1, s * 1.1 + 0.05), nv = v * (1 - 0.42 * s);
      double c = nv * ns, x = c * (1 - Math.Abs((nh / 60) % 2 - 1)), m = nv - c;
      double rr, gg, bb;
      // 220 graus: entre 180 e 240 -> (0, x, c)
      rr = 0; gg = x; bb = c;
      int R = (int)Math.Round((rr + m) * 255), G = (int)Math.Round((gg + m) * 255), B = (int)Math.Round((bb + m) * 255);
      px[i] = (a << 24) | (R << 16) | (G << 8) | B;
    }
  }

  // efeito solto: fundo some (alfa suave pela distancia da cor do fundo) e as bordas do corte apagam aos poucos
  public static void Efeito(int[] px, int w, int h, int fundo, int borda, bool redondo) {
    int fr = (fundo >> 16) & 255, fg = (fundo >> 8) & 255, fb = fundo & 255;
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
      int i = y * w + x, p = px[i];
      int dr = ((p >> 16) & 255) - fr, dg = ((p >> 8) & 255) - fg, db = (p & 255) - fb;
      double dist = Math.Sqrt(dr * dr + dg * dg + db * db);
      double a = Math.Max(0, Math.Min(1, (dist - 18) / 50.0));
      int e = Math.Min(Math.Min(x, w - 1 - x), Math.Min(y, h - 1 - y));
      if (e < borda) a *= (double)e / borda;
      // redondo: apaga do meio pra fora em elipse (explosao cortada na borda da sheet)
      if (redondo) {
        double nx = (x - w / 2.0) / (w / 2.0), ny = (y - h / 2.0) / (h / 2.0), rr = Math.Sqrt(nx * nx + ny * ny);
        a *= Math.Max(0, Math.Min(1, (1.0 - rr) / 0.3));
      }
      px[i] = ((int)Math.Round(a * 255) << 24) | (p & 0xFFFFFF);
    }
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing

$r = Get-Content $Receita -Raw -Encoding UTF8 | ConvertFrom-Json
$base = Split-Path (Resolve-Path $Receita) -Parent
function Caminho($p) { if ([IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $base $p } }

$pecas = @()
$fundo = $null
foreach ($pc in $r.pecas) {
  $w = 0; $h = 0
  $px = [LegadoPrep]::Load((Caminho $pc.arquivo), [ref]$w, [ref]$h)
  $cor = [LegadoPrep]::Fundo($px, $w, $h)
  if ($null -eq $fundo) { $fundo = $cor }
  foreach ($a in @($pc.apagar)) { if ($a) { [LegadoPrep]::Pintar($px, $w, $h, $a[0], $a[1], $a[2], $a[3], $cor) } }
  if ($pc.corte) {
    $c = $pc.corte
    $px = [LegadoPrep]::Cortar($px, $w, $c[0], $c[1], $c[2], $c[3]); $w = $c[2]; $h = $c[3]
  }
  # "amarelo": [[x,y,w,h]] (dentro do pedaco ja cortado): tira so o fogo/clarao amarelo que
  # vazou do quadro vizinho (ex.: ponta do tiro do quadro anterior)
  # "sombraEscura": [y0, y1] -> tira a elipse preta de sombra no chao nessa faixa
  if ($pc.sombraEscura) { [LegadoPrep]::TirarSombraEscura($px, $w, $h, $pc.sombraEscura[0], $pc.sombraEscura[1], $cor) }
  foreach ($a in @($pc.amarelo)) { if ($a) { [LegadoPrep]::TirarAmarelo($px, $w, $h, $a[0], $a[1], $a[2], $a[3], $cor) } }
  $pecas += [pscustomobject]@{ px = $px; w = $w; h = $h }
}

if ($r.efeito) {
  $p = $pecas[0]
  if ($r.azul) { [LegadoPrep]::Azul($p.px) }
  [LegadoPrep]::Efeito($p.px, $p.w, $p.h, $fundo, 24, [bool]$r.redondo)
  New-Item -ItemType Directory -Force (Split-Path (Caminho $r.saida) -Parent) | Out-Null
  [LegadoPrep]::Save($p.px, $p.w, $p.h, (Caminho $r.saida))
  "efeito {0}x{1} -> {2}" -f $p.w, $p.h, $r.saida
  return
}

$esp = 40
if ($r.empilhar) {
  $W = ($pecas | Measure-Object w -Maximum).Maximum; $H = ($pecas | Measure-Object h -Sum).Sum + $esp * ($pecas.Count - 1)
} else {
  $W = ($pecas | Measure-Object w -Sum).Sum + $esp * ($pecas.Count - 1); $H = ($pecas | Measure-Object h -Maximum).Maximum
}
$out = New-Object int[] ($W * $H)
[LegadoPrep]::Pintar($out, $W, $H, 0, 0, $W, $H, $fundo)
$pos = 0
foreach ($p in $pecas) {
  # lado a lado: alinha pela base (chao); empilhado: alinha pela esquerda
  if ($r.empilhar) { [LegadoPrep]::Colar($out, $W, $p.px, $p.w, $p.h, 0, $pos); $pos += $p.h + $esp }
  else { [LegadoPrep]::Colar($out, $W, $p.px, $p.w, $p.h, $pos, $H - $p.h); $pos += $p.w + $esp }
}
if ($r.azul) { [LegadoPrep]::Azul($out) }
$saida = Caminho $r.saida
New-Item -ItemType Directory -Force (Split-Path $saida -Parent) | Out-Null
[LegadoPrep]::Save($out, $W, $H, $saida)
"sheet {0}x{1} ({2} pecas) -> {3}" -f $W, $H, $pecas.Count, $r.saida

