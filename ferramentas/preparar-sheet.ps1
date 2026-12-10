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
        "xadrez": true,                // opcional: fundo xadrez cinza desenhado -> cinza liso
        "escala": 1.2                  // opcional: muda o tamanho do pedaco
      }
    ]
  }
  Efeito solto (sem boneco, pra desenhar por cima no jogo):
  { "efeito": true, "saida": "x.png", "azul": true, "pecas": [{ "arquivo": "...", "corte": [...] }] }
  -> tira o fundo com transparencia suave e apaga as bordas cortadas aos poucos ("borda": 0 nao apaga).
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
  public static void TirarVerde(int[] px, int cor) {
    for (int i = 0; i < px.Length; i++) {
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      if (g > r + 18 && g > b + 12) px[i] = cor;
    }
  }
  public static void TirarSombraEscura(int[] px, int w, int h, int y0, int y1, int cor, int lim = 10) {
    int fr = (cor >> 16) & 255, fg = (cor >> 8) & 255, fb = cor & 255;
    Func<int, bool> fundo = i => {
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      if (Math.Abs(r - fr) + Math.Abs(g - fg) + Math.Abs(b - fb) < 40) return true;
      int mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b));
      return mx - mn <= 9 && mx <= fr + lim;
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
  // xadrez cinza "de transparencia" desenhado no fundo (sheet sem alfa de verdade): acha a grade
  // (tamanho e posicao das casas) e as duas cores, e troca o fundo por uma cor lisa. Pixel de brilho
  // misturado com a casa (aura, laser) e "desmisturado" da cor da casa e misturado de novo com a cor lisa
  public static int Xadrez(int[] px, int w, int h, int lisa) {
    var lum = new int[w * h]; var neutro = new bool[w * h];
    var hist = new int[256];
    for (int i = 0; i < px.Length; i++) {
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      lum[i] = (r + g + b) / 3;
      neutro[i] = Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b)) <= 10;
      if (neutro[i]) hist[lum[i]]++;
    }
    // as duas cores: dois picos do histograma dos cinzas (ignora preto puro e branco puro)
    int c1 = 20; for (int v = 20; v < 240; v++) if (hist[v] > hist[c1]) c1 = v;
    int c2 = -1; for (int v = 20; v < 240; v++) if (Math.Abs(v - c1) > 18 && (c2 < 0 || hist[v] > hist[c2])) c2 = v;
    int L = Math.Max(c1, c2), D = Math.Min(c1, c2);
    Func<int, int> perto = i => !neutro[i] ? 0 : Math.Abs(lum[i] - L) <= 8 ? 1 : Math.Abs(lum[i] - D) <= 8 ? 2 : 0;
    // onde o fundo troca de cor (claro <-> escuro): linhas da grade
    var hx = new double[w + 1]; var hy = new double[h + 1];
    for (int y = 0; y < h; y++) for (int x = 0; x < w - 2; x++) {
      int a = perto(y * w + x), b = perto(y * w + x + 2);
      if (a != 0 && b != 0 && a != b) hx[x + 1] += 1;
    }
    for (int y = 0; y < h - 2; y++) for (int x = 0; x < w; x++) {
      int a = perto(y * w + x), b = perto((y + 2) * w + x);
      if (a != 0 && b != 0 && a != b) hy[y + 1] += 1;
    }
    // linhas da grade: onde as trocas se concentram (a sheet pode ter pedacos com a grade deslocada)
    double perX, perY;
    var lx = Linhas(hx, w, out perX); var ly = Linhas(hy, h, out perY);
    // casa de cada pixel e distancia ate a linha mais proxima
    var cx = new int[w]; var dx = new double[w]; var cy = new int[h]; var dyl = new double[h];
    Casas(lx, w, cx, dx); Casas(ly, h, cy, dyl);
    int nx = lx.Count + 1, ny = ly.Count + 1;
    // cor de cada casa: maioria dos pixels de fundo dentro dela
    var voto = new int[nx * ny]; var cont = new int[nx * ny];
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
      if (dx[x] < 2 || dyl[y] < 2) continue;
      int k = perto(y * w + x); if (k == 0) continue;
      int c = cy[y] * nx + cx[x]; voto[c] += k == 1 ? 1 : -1; cont[c]++;
    }
    var claro = new int[nx * ny];   // 1 claro, 2 escuro, 0 nao sei
    for (int c = 0; c < claro.Length; c++) if (cont[c] >= 12) claro[c] = voto[c] >= 0 ? 1 : 2;
    // casa toda coberta: a cor vem do vizinho (xadrez alterna)
    for (int volta = 0; volta < nx + ny; volta++) {
      bool mudou = false;
      for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++) {
        int c = j * nx + i; if (claro[c] != 0) continue;
        int viz = 0;
        if (i > 0 && claro[c - 1] != 0) viz = claro[c - 1];
        else if (i < nx - 1 && claro[c + 1] != 0) viz = claro[c + 1];
        else if (j > 0 && claro[c - nx] != 0) viz = claro[c - nx];
        else if (j < ny - 1 && claro[c + nx] != 0) viz = claro[c + nx];
        if (viz != 0) { claro[c] = 3 - viz; mudou = true; }
      }
      if (!mudou) break;
    }
    int lr = (lisa >> 16) & 255, lg = (lisa >> 8) & 255, lb = lisa & 255;
    // candidatos a fundo; depois so ficam os pedacos ligados a borda ou que pegam casa clara E escura
    // (um cinza escuro dentro da capa preta so "parece" a casa escura: nao e fundo)
    var cand = new bool[w * h]; var cor = new int[w * h];
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
      int i = y * w + x;
      int B = claro[cy[y] * nx + cx[x]] == 2 ? D : L; cor[i] = B;
      bool linha = dx[x] < 1.6 || dyl[y] < 1.6;
      cand[i] = neutro[i] && (Math.Abs(lum[i] - B) <= 12 || (linha && lum[i] >= D - 8 && lum[i] <= L + 8));
    }
    var comp = new int[w * h]; for (int i = 0; i < comp.Length; i++) comp[i] = -1;
    var pilha = new int[w * h]; var ok = new System.Collections.Generic.List<bool>();
    for (int s = 0; s < w * h; s++) {
      if (!cand[s] || comp[s] >= 0) continue;
      int id = ok.Count, sp = 0, nL = 0, nD = 0; bool borda = false;
      comp[s] = id; pilha[sp++] = s;
      while (sp > 0) {
        int c = pilha[--sp], x0 = c % w, y0 = c / w;
        if (x0 == 0 || y0 == 0 || x0 == w - 1 || y0 == h - 1) borda = true;
        if (cor[c] == L) nL++; else nD++;
        for (int k = 0; k < 4; k++) {
          int x1 = x0 + (k == 0 ? 1 : k == 1 ? -1 : 0), y1 = y0 + (k == 2 ? 1 : k == 3 ? -1 : 0);
          if (x1 < 0 || y1 < 0 || x1 >= w || y1 >= h) continue;
          int j = y1 * w + x1; if (!cand[j] || comp[j] >= 0) continue;
          comp[j] = id; pilha[sp++] = j;
        }
      }
      ok.Add(borda || (nL >= 15 && nD >= 15));
    }
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
      int i = y * w + x;
      int B = cor[i];
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      if (cand[i] && ok[comp[i]]) { px[i] = lisa; continue; }
      // so brilho colorido (aura, laser) ou claro e desmisturado; preto/cinza do boneco fica como esta
      int sat = Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b));
      if (sat < 30 && lum[i] < L + 15) continue;
      // brilho por cima da casa: alfa pela distancia da cor da casa
      double dr = r - B, dg = g - B, db = b - B, dist = Math.Sqrt(dr * dr + dg * dg + db * db);
      double a = Math.Min(1, dist / 90.0);
      if (a >= 1 || a <= 0) continue;
      double fr = B + dr / a, fg = B + dg / a, fb = B + db / a;
      fr = Math.Max(0, Math.Min(255, fr)); fg = Math.Max(0, Math.Min(255, fg)); fb = Math.Max(0, Math.Min(255, fb));
      int R = (int)Math.Round(a * fr + (1 - a) * lr), G = (int)Math.Round(a * fg + (1 - a) * lg), Bl = (int)Math.Round(a * fb + (1 - a) * lb);
      px[i] = unchecked((int)0xFF000000) | (R << 16) | (G << 8) | Bl;
    }
    // sobras: cinza entre as duas cores encostado no fundo liso (emenda de pedacos da sheet) tambem e fundo
    var fila = new int[w * h]; int qh = 0, qt = 0; var vis = new bool[w * h];
    for (int i = 0; i < px.Length; i++) if (px[i] == lisa) { vis[i] = true; fila[qt++] = i; }
    while (qh < qt) {
      int c = fila[qh++], x0 = c % w, y0 = c / w;
      for (int k = 0; k < 4; k++) {
        int x1 = x0 + (k == 0 ? 1 : k == 1 ? -1 : 0), y1 = y0 + (k == 2 ? 1 : k == 3 ? -1 : 0);
        if (x1 < 0 || y1 < 0 || x1 >= w || y1 >= h) continue;
        int j = y1 * w + x1; if (vis[j]) continue;
        if (neutro[j] && lum[j] >= D + 6 && lum[j] <= L + 8) { vis[j] = true; px[j] = lisa; fila[qt++] = j; }
      }
    }
    return (int)Math.Round(perX * 100);
  }
  // picos do histograma de trocas = linhas da grade; buracos (atras do boneco) sao preenchidos pelo passo
  static System.Collections.Generic.List<double> Linhas(double[] hist, int n, out double per) {
    var sm = new double[hist.Length];
    for (int i = 0; i < hist.Length; i++) for (int k = -1; k <= 1; k++) { int j = i + k; if (j >= 0 && j < hist.Length) sm[i] += hist[j]; }
    double mx = 0; foreach (var v in sm) mx = Math.Max(mx, v);
    var picos = new System.Collections.Generic.List<double>();
    for (int i = 0; i < sm.Length; i++) {
      if (sm[i] < mx * 0.12) continue;
      bool max = true; for (int k = -3; k <= 3; k++) { int j = i + k; if (j >= 0 && j < sm.Length && (sm[j] > sm[i] || (sm[j] == sm[i] && j < i))) max = false; }
      if (!max) continue;
      double s = 0, sw = 0; for (int k = -2; k <= 2; k++) { int j = i + k; if (j >= 0 && j < hist.Length) { s += hist[j] * j; sw += hist[j]; } }
      picos.Add(sw > 0 ? s / sw : i);
    }
    var gaps = new System.Collections.Generic.List<double>();
    for (int k = 1; k < picos.Count; k++) gaps.Add(picos[k] - picos[k - 1]);
    gaps.Sort(); per = gaps.Count > 0 ? gaps[gaps.Count / 2] : 20;
    var l = new System.Collections.Generic.List<double>();
    if (picos.Count == 0) return l;
    for (double v = picos[0] - per; v > -per; v -= per) l.Insert(0, v);
    for (int k = 0; k < picos.Count; k++) {
      l.Add(picos[k]);
      if (k + 1 < picos.Count) {
        double g = picos[k + 1] - picos[k]; int m = (int)Math.Round(g / per);
        for (int q = 1; q < m; q++) l.Add(picos[k] + g * q / m);
      }
    }
    for (double v = picos[picos.Count - 1] + per; v < n + per; v += per) l.Add(v);
    return l;
  }
  static void Casas(System.Collections.Generic.List<double> l, int n, int[] casa, double[] dist) {
    int k = 0;
    for (int x = 0; x < n; x++) {
      while (k < l.Count && l[k] <= x) k++;
      casa[x] = k;
      double d = 1e9;
      if (k > 0) d = Math.Min(d, x - l[k - 1]);
      if (k < l.Count) d = Math.Min(d, l[k] - x);
      dist[x] = d;
    }
  }
  // muda o tamanho do pedaco (pra bonecos de sheets diferentes ficarem do mesmo tamanho)
  public static int[] Redimensionar(int[] px, int w, int h, int nw, int nh) {
    using (var src = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
      var d = src.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
      for (int y = 0; y < h; y++) Marshal.Copy(px, y * w, IntPtr.Add(d.Scan0, y * d.Stride), w);
      src.UnlockBits(d);
      using (var dst = new Bitmap(nw, nh, PixelFormat.Format32bppArgb)) {
        using (var g = Graphics.FromImage(dst)) {
          g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
          g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
          using (var ia = new ImageAttributes()) {
            ia.SetWrapMode(System.Drawing.Drawing2D.WrapMode.TileFlipXY);
            g.DrawImage(src, new Rectangle(0, 0, nw, nh), 0, 0, w, h, GraphicsUnit.Pixel, ia);
          }
        }
        var e = dst.LockBits(new Rectangle(0, 0, nw, nh), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        var o = new int[nw * nh];
        for (int y = 0; y < nh; y++) Marshal.Copy(IntPtr.Add(e.Scan0, y * e.Stride), o, y * nw, nw);
        dst.UnlockBits(e);
        return o;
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

  // efeito em fundo VERDE (chroma key): alfa pelo quanto o pixel e mais verde que vermelho/azul,
  // e tira o verde que sobra no contorno (despill)
  public static void Chroma(int[] px, int w, int h, int borda) {
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
      int i = y * w + x, p = px[i];
      int r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255, mx = Math.Max(r, b), k = g - mx;
      double a = Math.Max(0, Math.Min(1, (110 - k) / 85.0));
      if (k > 0) g = mx;
      int e = Math.Min(Math.Min(x, w - 1 - x), Math.Min(y, h - 1 - y));
      if (e < borda) a *= (double)e / borda;
      px[i] = ((int)Math.Round(a * 255) << 24) | (r << 16) | (g << 8) | b;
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
  # "xadrez": true -> fundo xadrez cinza vira cinza liso (antes de tudo)
  if ($pc.xadrez) {
    $lisa = [int]0xFF808080 -bor 0
    $per = [LegadoPrep]::Xadrez($px, $w, $h, $lisa)
    "  xadrez: casa de {0:0.00} px ({1})" -f ($per / 100), (Split-Path $pc.arquivo -Leaf)
    $cor = $lisa
  } else { $cor = [LegadoPrep]::Fundo($px, $w, $h) }
  if ($null -eq $fundo) { $fundo = $cor }
  foreach ($a in @($pc.apagar)) { if ($a) { [LegadoPrep]::Pintar($px, $w, $h, $a[0], $a[1], $a[2], $a[3], $cor) } }
  if ($pc.corte) {
    $c = $pc.corte
    $px = [LegadoPrep]::Cortar($px, $w, $c[0], $c[1], $c[2], $c[3]); $w = $c[2]; $h = $c[3]
  }
  # "amarelo": [[x,y,w,h]] (dentro do pedaco ja cortado): tira so o fogo/clarao amarelo que
  # vazou do quadro vizinho (ex.: ponta do tiro do quadro anterior)
  # "sombraEscura": [y0, y1] -> tira a elipse preta de sombra no chao nessa faixa
  # "sombraEscura": [y0, y1, limite] -> limite = quanto mais claro que o fundo a sombra pode ser (padrao 10)
  if ($pc.sombraEscura) { $lim = 10; if ($pc.sombraEscura.Count -gt 2) { $lim = [int]$pc.sombraEscura[2] }; [LegadoPrep]::TirarSombraEscura($px, $w, $h, $pc.sombraEscura[0], $pc.sombraEscura[1], $cor, $lim) }
  # "tirarVerde": true -> pixel esverdeado (contorno do fundo verde no JPG) vira fundo (so pra boneco sem verde)
  if ($pc.tirarVerde) { [LegadoPrep]::TirarVerde($px, $cor) }
  foreach ($a in @($pc.amarelo)) { if ($a) { [LegadoPrep]::TirarAmarelo($px, $w, $h, $a[0], $a[1], $a[2], $a[3], $cor) } }
  # "escala": 1.3 -> aumenta/diminui o pedaco (bonecos de sheets com tamanhos diferentes)
  if ($pc.escala -and [double]$pc.escala -ne 1) {
    $nw = [int][Math]::Round($w * [double]$pc.escala); $nh = [int][Math]::Round($h * [double]$pc.escala)
    $px = [LegadoPrep]::Redimensionar($px, $w, $h, $nw, $nh); $w = $nw; $h = $nh
  }
  $pecas += [pscustomobject]@{ px = $px; w = $w; h = $h; fundo = $cor }
}

if ($r.efeito) {
  # varios pedacos: um arquivo pra cada ("saida" com {0} = numero 01, 02...)
  $k = 0
  foreach ($p in $pecas) {
    $k++
    if ($r.azul) { [LegadoPrep]::Azul($p.px) }
    $borda = 24; if ($null -ne $r.borda) { $borda = [int]$r.borda }   # "borda": 0 = nao apaga as bordas (pedaco que repete, ex.: corrente)
    if ($r.verde) { [LegadoPrep]::Chroma($p.px, $p.w, $p.h, $borda) } else { [LegadoPrep]::Efeito($p.px, $p.w, $p.h, $p.fundo, $borda, [bool]$r.redondo) }   # "verde": true = fundo verde (chroma)
    $arq = Caminho ($r.saida -f $k.ToString('00'))
    New-Item -ItemType Directory -Force (Split-Path $arq -Parent) | Out-Null
    [LegadoPrep]::Save($p.px, $p.w, $p.h, $arq)
    "efeito {0}x{1} -> {2}" -f $p.w, $p.h, (Split-Path $arq -Leaf)
  }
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

