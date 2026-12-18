<#
  LEGADO - separa quadros grudados de uma sheet (efeito solto na frente da mao, cruz do quadro vizinho)
  e monta uma _sheet.png com os quadros bem espaçados, pro recortar-sprites.ps1.
  Uso: powershell -ExecutionPolicy Bypass -File ferramentas\espacar-quadros.ps1 -Receita receita.json
  Receita:
  { "saida": "../../frames/especial/_sheet.png", "dist": 60,
    "linhas": [ { "arquivo": "../sheets-originais/X.jpg", "y": [0, 385], "cortes": [0, 180, 358, 1376] } ] }
  Cada pedaço (manchas ligadas, que não são o fundo) vai pro quadro em que cai o centro dele
  ("cortes" = limites em x entre os quadros; o que passa do último limite é descartado).
#>
param([Parameter(Mandatory = $true)][string]$Receita)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$code = @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Espacar {
  static int[] Ler(Bitmap b) {
    int w = b.Width, h = b.Height;
    var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb); using (var g = Graphics.FromImage(bmp)) g.DrawImage(b, 0, 0, w, h);
    var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
    var px = new int[w * h]; for (int y = 0; y < h; y++) Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * w, w);
    bmp.UnlockBits(d); bmp.Dispose(); return px;
  }
  // devolve, pra cada quadro, a lista de pixels (índices) e a caixa
  public static bool TirarVerde = false;   // "tirarVerde": true na receita: contorno esverdeado do JPG fica de fora
  public static List<int[]> Quadros(string arq, int y0, int y1, int[] cortes, int dist, out int[] px, out int w, out int fundo) {
    var b = new Bitmap(arq); w = b.Width; int h = b.Height; px = Ler(b); b.Dispose();
    fundo = px[2 * w + 2];
    int fr = (fundo >> 16) & 255, fg0 = (fundo >> 8) & 255, fb = fundo & 255;
    var fg = new bool[w * h];
    for (int y = y0; y < Math.Min(h, y1); y++) for (int x = 0; x < w; x++) {
      int c = px[y * w + x], r = (c >> 16) & 255, g = (c >> 8) & 255, bb = c & 255;
      fg[y * w + x] = Math.Sqrt((r - fr) * (r - fr) + (g - fg0) * (g - fg0) + (bb - fb) * (bb - fb)) > dist && !(TirarVerde && g > r + 18 && g > bb + 12);
    }
    int nq = cortes.Length - 1;
    var listas = new List<int>[nq]; for (int i = 0; i < nq; i++) listas[i] = new List<int>();
    var vis = new bool[w * h]; var st = new Stack<int>();
    for (int i = 0; i < w * h; i++) {
      if (!fg[i] || vis[i]) continue;
      var comp = new List<int>(); vis[i] = true; st.Push(i); long sx = 0;
      while (st.Count > 0) {
        int k = st.Pop(); comp.Add(k); int x = k % w, y = k / w; sx += x;
        for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
          int nx = x + dx, ny = y + dy; if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          int q = ny * w + nx; if (fg[q] && !vis[q]) { vis[q] = true; st.Push(q); }
        }
      }
      double cx = (double)sx / comp.Count;
      for (int qd = 0; qd < nq; qd++) if (cx >= cortes[qd] && cx < cortes[qd + 1]) { listas[qd].AddRange(comp); break; }
    }
    var res = new List<int[]>(); foreach (var l in listas) res.Add(l.ToArray()); return res;
  }
  // modo "caixas": cada pedaço vai pra caixa que contém o centro dele (a de centro mais perto, se mais de uma);
  // cada caixa vira um png do tamanho dela, com o fundo liso e só os pedaços dela
  public static void Caixas(string arq, int[][] caixas, int dist, string[] saidas) {
    var b = new Bitmap(arq); int w = b.Width, h = b.Height; var px = Ler(b); b.Dispose();
    int fundo = px[2 * w + 2], fr = (fundo >> 16) & 255, fg0 = (fundo >> 8) & 255, fb = fundo & 255;
    var fg = new bool[w * h];
    for (int i = 0; i < w * h; i++) { int c = px[i], r = (c >> 16) & 255, g = (c >> 8) & 255, bb = c & 255;
      fg[i] = Math.Sqrt((r - fr) * (r - fr) + (g - fg0) * (g - fg0) + (bb - fb) * (bb - fb)) > dist; }
    var dono = new int[w * h]; for (int i = 0; i < w * h; i++) dono[i] = -1;
    var vis = new bool[w * h]; var st = new Stack<int>();
    for (int i = 0; i < w * h; i++) {
      if (!fg[i] || vis[i]) continue;
      var comp = new List<int>(); vis[i] = true; st.Push(i); long sx = 0, sy = 0;
      while (st.Count > 0) { int k = st.Pop(); comp.Add(k); int x = k % w, y = k / w; sx += x; sy += y;
        for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) { int nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue; int q = ny * w + nx; if (fg[q] && !vis[q]) { vis[q] = true; st.Push(q); } } }
      double cx = (double)sx / comp.Count, cy = (double)sy / comp.Count; int melhor = -1; double md = 1e18;
      for (int q = 0; q < caixas.Length; q++) { var c = caixas[q];
        if (cx < c[0] || cx >= c[0] + c[2] || cy < c[1] || cy >= c[1] + c[3]) continue;
        double ddx = cx - (c[0] + c[2] / 2.0), ddy = cy - (c[1] + c[3] / 2.0), d2 = ddx * ddx + ddy * ddy;
        if (d2 < md) { md = d2; melhor = q; } }
      if (melhor >= 0) foreach (int k in comp) dono[k] = melhor;
    }
    for (int q = 0; q < caixas.Length; q++) {
      var c = caixas[q]; int cw = c[2], ch = c[3]; var o = new int[cw * ch];
      // perto = até 3 px de um pixel deste quadro (o contorno suave dele); o resto do fundo fica liso
      bool[] meu = new bool[cw * ch], perto = new bool[cw * ch];
      for (int y = 0; y < ch; y++) for (int x = 0; x < cw; x++) { int sx2 = c[0] + x, sy2 = c[1] + y;
        if (sx2 >= 0 && sy2 >= 0 && sx2 < w && sy2 < h && dono[sy2 * w + sx2] == q) meu[y * cw + x] = true; }
      for (int y = 0; y < ch; y++) for (int x = 0; x < cw; x++) { if (!meu[y * cw + x]) continue;
        for (int dy = -3; dy <= 3; dy++) for (int dx = -3; dx <= 3; dx++) { int nx = x + dx, ny = y + dy;
          if (nx >= 0 && ny >= 0 && nx < cw && ny < ch) perto[ny * cw + nx] = true; } }
      for (int y = 0; y < ch; y++) for (int x = 0; x < cw; x++) {
        int sx2 = c[0] + x, sy2 = c[1] + y; int v = fundo;
        if (sx2 >= 0 && sy2 >= 0 && sx2 < w && sy2 < h) { int k = sy2 * w + sx2;
          // pixel deste quadro, ou fundo encostado nele, fica como está; o resto (outro quadro, brilho solto) vira fundo
          if (dono[k] == q || (!fg[k] && perto[y * cw + x])) v = px[k]; }
        o[y * cw + x] = v | unchecked((int)0xFF000000); }
      var bmp = new Bitmap(cw, ch, PixelFormat.Format32bppArgb);
      var d = bmp.LockBits(new Rectangle(0, 0, cw, ch), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
      for (int y = 0; y < ch; y++) Marshal.Copy(o, y * cw, IntPtr.Add(d.Scan0, y * d.Stride), cw);
      bmp.UnlockBits(d); bmp.Save(saidas[q], ImageFormat.Png); bmp.Dispose();
    }
  }
  public static void Montar(List<int[]> quadros, List<int[]> pxs, List<int> ws, int fundo, int vao, string saida) {
    // caixa de cada quadro
    var caixas = new List<int[]>(); int altura = 0, largura = vao;
    for (int i = 0; i < quadros.Count; i++) {
      int w = ws[i], x0 = int.MaxValue, y0 = int.MaxValue, x1 = -1, y1 = -1;
      foreach (int k in quadros[i]) { int x = k % w, y = k / w; if (x < x0) x0 = x; if (y < y0) y0 = y; if (x > x1) x1 = x; if (y > y1) y1 = y; }
      if (x1 < 0) { x0 = y0 = 0; x1 = y1 = 0; }
      caixas.Add(new[] { x0, y0, x1, y1 }); altura = Math.Max(altura, y1 - y0 + 1); largura += x1 - x0 + 1 + vao;
    }
    altura += 2 * vao;
    var o = new int[largura * altura]; for (int i = 0; i < o.Length; i++) o[i] = fundo | unchecked((int)0xFF000000);
    int ox = vao;
    for (int i = 0; i < quadros.Count; i++) {
      var c = caixas[i]; int w = ws[i], hq = c[3] - c[1] + 1, oy = altura - vao - hq;   // todos apoiados embaixo
      foreach (int k in quadros[i]) { int x = k % w - c[0], y = k / w - c[1]; o[(oy + y) * largura + ox + x] = pxs[i][k] | unchecked((int)0xFF000000); }
      ox += c[2] - c[0] + 1 + vao;
    }
    var bmp = new Bitmap(largura, altura, PixelFormat.Format32bppArgb);
    var d = bmp.LockBits(new Rectangle(0, 0, largura, altura), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
    for (int y = 0; y < altura; y++) Marshal.Copy(o, y * largura, IntPtr.Add(d.Scan0, y * d.Stride), largura);
    bmp.UnlockBits(d); bmp.Save(saida, ImageFormat.Png); bmp.Dispose();
  }
}
'@
if (-not ('Espacar' -as [type])) { Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing }
$rc = Get-Content $Receita -Raw -Encoding UTF8 | ConvertFrom-Json
$base = Split-Path (Resolve-Path $Receita) -Parent
$dist = if ($rc.dist) { [int]$rc.dist } else { 60 }
[Espacar]::TirarVerde = [bool]$rc.tirarVerde
if ($rc.caixas) {
  # { "arquivo": "...", "saida": "../limpos/tigre-{0}.png", "caixas": [[x,y,w,h], ...] }
  $arq = Join-Path $base $rc.arquivo
  $cx = @($rc.caixas | ForEach-Object { ,([int[]]$_) })
  $saidas = @(); for ($i = 0; $i -lt $cx.Count; $i++) { $saidas += [IO.Path]::GetFullPath((Join-Path $base ($rc.saida -f ('{0:D2}' -f ($i + 1))))) }
  New-Item -ItemType Directory -Force (Split-Path $saidas[0] -Parent) | Out-Null
  [Espacar]::Caixas($arq, [int[][]]$cx, $dist, [string[]]$saidas)
  "{0} caixas -> {1}" -f $cx.Count, $rc.saida
  return
}
$quadros = New-Object 'System.Collections.Generic.List[int[]]'
$pxs = New-Object 'System.Collections.Generic.List[int[]]'
$ws = New-Object 'System.Collections.Generic.List[int]'
$fundo = 0
foreach ($ln in $rc.linhas) {
  $arq = Join-Path $base $ln.arquivo
  $px = $null; $w = 0; $f = 0
  $qs = [Espacar]::Quadros($arq, [int]$ln.y[0], [int]$ln.y[1], [int[]]$ln.cortes, $dist, [ref]$px, [ref]$w, [ref]$f)
  $fundo = $f
  foreach ($q in $qs) { $quadros.Add($q); $pxs.Add($px); $ws.Add($w) }
}
# "pular": [2, 4]: deixa esses quadros de fora (contando de 0, na ordem final)
if ($rc.pular) {
  $fora = @($rc.pular | ForEach-Object { [int]$_ })
  foreach ($i in ($fora | Sort-Object -Descending)) { $quadros.RemoveAt($i); $pxs.RemoveAt($i); $ws.RemoveAt($i) }
}
$saida = [IO.Path]::GetFullPath((Join-Path $base $rc.saida))
New-Item -ItemType Directory -Force (Split-Path $saida -Parent) | Out-Null
[Espacar]::Montar($quadros, $pxs, $ws, $fundo, 120, $saida)
"{0} quadros -> {1}" -f $quadros.Count, $rc.saida
