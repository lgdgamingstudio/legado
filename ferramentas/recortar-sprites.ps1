<#
  LEGADO - recortador de sprite sheets
  Uso:  powershell -ExecutionPolicy Bypass -File ferramentas\recortar-sprites.ps1 -Personagem natsu

  Para cada pasta frames\<animacao>\ que tiver um _sheet.jpg/_sheet.png:
   - detecta a cor de fundo pelos cantos da imagem e remove (fica transparente)
   - separa cada boneco da sheet (da esquerda pra direita)
   - aplica a escala da animacao (arquivo frames\escala.txt) para todas
     as animacoes ficarem do mesmo tamanho
   - salva <personagem>_<animacao>_01.png, _02.png ... todos do mesmo tamanho,
     alinhados pelo pe (mesma linha do chao e mesmo ponto central dos pes)
   - salva previas em frames\_preview\ e um comparativo de escala (_lineup.png)
   - gera frames\<personagem>.json com tamanho e ancora de cada animacao (pro jogo)
#>
param(
  [Parameter(Mandatory = $true)][string]$Personagem,
  [int]$Tolerancia = 60,
  # -So queda,levantar: refaz só essas animações (as outras ficam como estão, inclusive a limpeza de rebarbas)
  [string[]]$So = @()
)

$ErrorActionPreference = 'Stop'
$So = @($So | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$raiz = Split-Path $PSScriptRoot -Parent
$dirPersonagem = @("lutadores", "bosses") |
  ForEach-Object { Join-Path $raiz "assets\sprites\$_\$Personagem" } |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $dirPersonagem) { throw "Personagem '$Personagem' nao encontrado em assets\sprites" }

$code = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;

public static class LegadoSlicer {
  public static int LastW, LastH, LastAX, LastAY, LastN;

  class Comp { public List<int> Pix = new List<int>(); public int MinX = int.MaxValue, MinY = int.MaxValue, MaxX = -1, MaxY = -1; }

  static int[] Load(string path, out int w, out int h) {
    using (var src = new Bitmap(path)) {
      w = src.Width; h = src.Height;
      using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
        using (var g = Graphics.FromImage(bmp)) g.DrawImage(src, 0, 0, w, h);
        return Pixels(bmp);
      }
    }
  }

  static int[] Pixels(Bitmap bmp) {
    int w = bmp.Width, h = bmp.Height;
    var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
    var px = new int[w * h];
    for (int y = 0; y < h; y++) Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * w, w);
    bmp.UnlockBits(d);
    return px;
  }

  static Bitmap ToBitmap(int[] px, int w, int h) {
    var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
    for (int y = 0; y < h; y++) Marshal.Copy(px, y * w, IntPtr.Add(d.Scan0, y * d.Stride), w);
    bmp.UnlockBits(d);
    return bmp;
  }

  static Bitmap Resize(Bitmap src, int w, int h) {
    var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    using (var g = Graphics.FromImage(dst)) {
      g.InterpolationMode = InterpolationMode.HighQualityBicubic;
      g.PixelOffsetMode = PixelOffsetMode.HighQuality;
      g.CompositingMode = CompositingMode.SourceCopy;
      using (var ia = new ImageAttributes()) {
        ia.SetWrapMode(WrapMode.TileFlipXY);
        g.DrawImage(src, new Rectangle(0, 0, w, h), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel, ia);
      }
    }
    return dst;
  }

  // remover sombra do chao: fundo "espalha" pela borda tambem por cinza neutro (sombra),
  // mas para no contorno escuro do boneco (cinzas dentro da roupa ficam)
  public static bool Sombra = false;
  public static int Esperado = 0;   // quantos quadros a sheet tem (0 = descobre sozinho)
  public static bool Grade = false;
  public static bool Tronco = false; // ancora pelo tronco (quadros no ar)
  public static bool Quadril = false; // ancora pelo meio do corpo (quadros em pe)
  public static int BuracoTol = 15; // "_buracotol=40": buraco fechado mais longe da cor do fundo ainda conta como fundo (JPG serrilhado)
  public static bool BuracoCabelo = true; // "semcabelo-X=1": nao devolve buraco cercado de cabelo nessa animacao (bolsao de fundo entre cabelo e braco)
  public static int CabeloDens = 25; // "_cabelodens=25": % de cabelo em volta pra contar como bolo de cabelo
  public static bool CabeloTodo = false; // "cabelotodo-queda=1": cabeca em qualquer altura (poses deitadas)
  public static int CabeloBorda = 0; // "_cabeloborda=4": vao entre cachos ate N px do fundo de fora nao e enchido (contorno cacheado)
  public static int CabeloTol = 0; // "_cabelotol=12": cabelo preto cresce na cabeca por pixels um pouco mais claros que o fundo
  public static int Fechar = 0; // "_fechar=3": fecha furinhos de fundo dentro do contorno
  public static bool Furos = false; // "_furos=1": furo fechado dentro do boneco volta pro boneco (roupa preta no fundo preto)
  public static int FurosVao = 600; // "_furosvao=600": furo desse tamanho pra cima e preto puro e vao de verdade (fica transparente)
  public static int FurosFechar = 3; // "_furosfechar=3": fecha frestas finas que entram pela borda (0 = nao)
  public static int FurosPreto = 6; // "_furospreto=6": brilho medio maximo de um vao de verdade
  public static int JuntarPerto = 0; // "juntarperto-X=30": junta pedaco a ate N px do outro (efeito solto na frente da mao)
  public static bool Juntar = false; // "_juntar=1" (ou "juntar-X=1"): pedacos na mesma coluna viram um boneco so
  public static double JuntarFracao = 0.5; // "_juntarfracao=0.5": quanto da largura do menor pedaco precisa cruzar
  public static bool SemModoPreto = false; // "_preto=0": fundo preto sem efeitos vai pelo corte normal (por pedaco)
  public static HashSet<int> Rebarba = null; // quadros (contando de 0) onde tira pontinhos claros soltos
  // pedacos claros (neutros ou azulados) pequenos que encostam no transparente: rebarba do fundo
  static void TirarRebarbas(int[] o, int W, int H) {
    Func<int, bool> claro = i => {
      int p = o[i]; if (((p >> 24) & 255) < 20) return false;
      int r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      return (r + g + b) / 3 >= 120 && b >= r - 12;   // amarelo do tiro (azul bem menor) fica
    };
    var vis = new bool[W * H]; var fila = new List<int>();
    for (int i = 0; i < o.Length; i++) {
      if (vis[i] || !claro(i)) continue;
      fila.Clear(); fila.Add(i); vis[i] = true; bool borda = false;
      for (int k = 0; k < fila.Count; k++) {
        int q = fila[k], x = q % W, y = q / W;
        for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
          int nx = x + ox, ny = y + oy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) { borda = true; continue; }
          int ni = ny * W + nx;
          if (((o[ni] >> 24) & 255) < 20) borda = true;
          else if (!vis[ni] && claro(ni)) { vis[ni] = true; fila.Add(ni); }
        }
      }
      // abaixo da cabeca (30% de cima) qualquer pontinho claro pequeno sai; em cima, so se encostar no vazio (mascara fica)
      int ymin = H; foreach (int q in fila) ymin = Math.Min(ymin, q / W);
      if ((borda && fila.Count < 60) || (ymin > H * 0.3 && fila.Count < 200)) foreach (int q in fila) o[q] = 0;
    }
  }
  // sheet de fundo branco: (1) contorno esbranquicado por fora da linha escura do boneco e
  // (2) buraquinhos brancos entre os dreads (fundo aparecendo no meio do cabelo)
  public static bool Limpar = false;
  // aura clara no fundo branco: a borda de fora fica esbranquicada. Tira 'voltas' camadas de pixel
  // bem claro (qualquer cor) encostado no vazio de fora
  public static int Clarao = 0;
  static void TirarClarao(int[] o, int W, int H, int voltas) {
    for (int v = 0; v < voltas; v++) {
      var tirar = new List<int>();
      for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        int i = y * W + x, p = o[i], a = (p >> 24) & 255; if (a < 110) continue;
        int lum = (((p >> 16) & 255) + ((p >> 8) & 255) + (p & 255)) / 3;
        if (lum < 200) continue;
        bool enc = false;
        for (int k = 0; k < 4 && !enc; k++) {
          int nx = x + (k == 0 ? 1 : k == 1 ? -1 : 0), ny = y + (k == 2 ? 1 : k == 3 ? -1 : 0);
          if (nx < 0 || ny < 0 || nx >= W || ny >= H || ((o[ny * W + nx] >> 24) & 255) < 110) enc = true;
        }
        if (enc) tirar.Add(i);
      }
      foreach (int i in tirar) o[i] = 0;
    }
    for (int i = 0; i < o.Length; i++) { int p = o[i], a = (p >> 24) & 255; if (a > 0 && a < 110 && (((p >> 16) & 255) + ((p >> 8) & 255) + (p & 255)) / 3 >= 190) o[i] = 0; }
  }
  // buraco fechado da cor exata do fundo vira transparente a partir deste tamanho (px da sheet).
  // Fundo branco: estampa branca da camiseta e a cruz do colar sao brancas tambem -> pede valor maior
  public static int BuracoMin = 30;
  static void LimparFundoBranco(int[] o, int W, int H) {
    Func<int, int> sat = p => Math.Max((p >> 16) & 255, Math.Max((p >> 8) & 255, p & 255)) - Math.Min((p >> 16) & 255, Math.Min((p >> 8) & 255, p & 255));
    Func<int, int> lum = p => (((p >> 16) & 255) + ((p >> 8) & 255) + (p & 255)) / 3;
    Func<int, bool> vazio = i => ((o[i] >> 24) & 255) < 110;   // meio transparente da borda conta como vazio
    Func<int, bool> branco = i => !vazio(i) && sat(o[i]) <= 20 && lum(o[i]) >= 150;
    // pixel meio transparente quase branco (mistura com o fundo) sai de vez
    for (int i = 0; i < o.Length; i++) {
      int a = (o[i] >> 24) & 255;
      if (a > 0 && a < 110 && lum(o[i]) >= 140 && sat(o[i]) <= 40) o[i] = 0;
    }
    // "fora": transparente ligado a borda da imagem (buraco pequeno dentro da roupa nao conta)
    var fora = new bool[W * H];
    Action marcarFora = () => {
      Array.Clear(fora, 0, fora.Length); var q = new List<int>();
      for (int x = 0; x < W; x++) foreach (int y in new[] { 0, H - 1 }) { int i = y * W + x; if (vazio(i) && !fora[i]) { fora[i] = true; q.Add(i); } }
      for (int y = 0; y < H; y++) foreach (int x in new[] { 0, W - 1 }) { int i = y * W + x; if (vazio(i) && !fora[i]) { fora[i] = true; q.Add(i); } }
      for (int k = 0; k < q.Count; k++) {
        int c = q[k], cx = c % W, cy = c / W;
        for (int d = 0; d < 4; d++) {
          int nx = cx + (d == 0 ? 1 : d == 1 ? -1 : 0), ny = cy + (d == 2 ? 1 : d == 3 ? -1 : 0);
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          int j = ny * W + nx; if (!fora[j] && vazio(j)) { fora[j] = true; q.Add(j); }
        }
      }
    };
    // (1) borda: tira pixel cinza-claro/branco encostado no vazio (2 voltas)
    for (int volta = 0; volta < 2; volta++) {
      var tirar = new List<int>(); marcarFora();
      for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        int i = y * W + x; if (!branco(i)) continue;
        bool encosta = false;
        for (int k = 0; k < 4 && !encosta; k++) {
          int nx = x + (k == 0 ? 1 : k == 1 ? -1 : 0), ny = y + (k == 2 ? 1 : k == 3 ? -1 : 0);
          if (nx < 0 || ny < 0 || nx >= W || ny >= H || fora[ny * W + nx]) encosta = true;
        }
        if (encosta) tirar.Add(i);
      }
      foreach (int i in tirar) o[i] = 0;
    }
    // cabelo: marrom escuro (vermelho > azul, nao muito claro)
    Func<int, bool> cabelo = i => {
      if (vazio(i)) return false; int p = o[i], r = (p >> 16) & 255, b = p & 255;
      // contorno dos dreads e quase preto: escuro conta sempre; meio-tom so se puxar pro marrom
      return lum(p) < 70 || (lum(p) < 120 && r - b > 8);
    };
    // (1b) pontas do cabelo: pixel claro na borda, encostado em cabelo e sem roupa/pele clara em volta
    // (mistura do marrom com o branco do fundo) â€” 3 voltas pra entrar nas frestas entre os dreads
    for (int volta = 0; volta < 3; volta++) {
      var tirar = new List<int>(); marcarFora();
      for (int y = 1; y < H - 1; y++) for (int x = 1; x < W - 1; x++) {
        int i = y * W + x; if (vazio(i) || lum(o[i]) < 135 || sat(o[i]) > 55) continue;
        int nVazio = 0, nDentro = 0, nCab = 0, nOpaco = 0;
        for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
          if (ox == 0 && oy == 0) continue; int j = (y + oy) * W + x + ox;
          if (vazio(j)) { if (fora[j]) nVazio++; else nDentro++; } else { nOpaco++; if (cabelo(j)) nCab++; }
        }
        // fresta de fora: metade cabelo basta; buraco de dentro: quase so cabelo em volta (roupa e colar ficam)
        if (nOpaco > 0 && ((nVazio > 0 && nCab * 2 >= nOpaco) || (nDentro > 0 && nCab * 4 >= nOpaco * 3))) tirar.Add(i);
      }
      foreach (int i in tirar) o[i] = 0;
    }
    // perto da camiseta creme (5x5): estampa e colar â€” nao mexe
    Func<int, bool> pertoCamiseta = i => {
      int cx = i % W, cy = i / W;
      for (int oy = -2; oy <= 2; oy++) for (int ox = -2; ox <= 2; ox++) {
        int nx = cx + ox, ny = cy + oy; if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
        int p = o[ny * W + nx]; if (((p >> 24) & 255) < 110) continue;
        int r = (p >> 16) & 255, g = (p >> 8) & 255, bl = p & 255;
        if (r > 190 && g > 170 && bl > 120 && r - bl > 15 && r - bl < 80) return true;
      }
      return false;
    };
    // (1c) fresta clara no meio dos dreads (mesmo sem encostar no vazio): pixel claro e neutro
    // com 5 ou mais dos 8 vizinhos de cabelo vira transparente (3 voltas)
    for (int volta = 0; volta < 3; volta++) {
      var tirar = new List<int>();
      for (int y = 1; y < H - 1; y++) for (int x = 1; x < W - 1; x++) {
        int i = y * W + x; if (vazio(i) || lum(o[i]) < 140 || sat(o[i]) > 40) continue;
        int nCab = 0, nVaz = 0;
        for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
          if (ox == 0 && oy == 0) continue; int j = (y + oy) * W + x + ox;
          if (vazio(j)) nVaz++; else if (cabelo(j)) nCab++;
        }
        if ((nCab >= 5 || (nCab >= 3 && nCab + nVaz >= 6)) && !pertoCamiseta(i)) tirar.Add(i);
      }
      foreach (int i in tirar) o[i] = 0;
    }
    // (2) ilhas brancas pequenas cercadas de cabelo (marrom escuro)
    var vis = new bool[W * H]; var fila = new List<int>();
    for (int s = 0; s < o.Length; s++) {
      if (vis[s] || vazio(s) || lum(o[s]) < 150 || sat(o[s]) > 40) continue;
      fila.Clear(); fila.Add(s); vis[s] = true;
      long nl = 0, ns = 0; int nv = 0, nc = 0; bool grande = false;
      for (int k = 0; k < fila.Count; k++) {
        int q = fila[k], x = q % W, y = q / W;
        for (int d = 0; d < 4; d++) {
          int nx = x + (d == 0 ? 1 : d == 1 ? -1 : 0), ny = y + (d == 2 ? 1 : d == 3 ? -1 : 0);
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          int ni = ny * W + nx; if (vis[ni]) continue;
          if (!vazio(ni) && lum(o[ni]) >= 150 && sat(o[ni]) <= 40) { vis[ni] = true; fila.Add(ni); if (fila.Count > 120) grande = true; }
          else if (!vazio(ni)) { nl += lum(o[ni]); ns += sat(o[ni]); nv++; if (cabelo(ni)) nc++; }
        }
        if (grande) break;
      }
      if (grande || nv == 0) continue;
      // so se quase toda a volta for cabelo (logo preto da camiseta e cruz do colar ficam)
      if (nc * 10 >= nv * 8 && !pertoCamiseta(s)) foreach (int q in fila) o[q] = 0;
    }
  }
  public static bool Nevoa = false; // fumaca clara (quase cor do fundo) vira semi-transparente
  public static bool SemSoltos = false; // descarta pedacinhos soltos (risco de movimento da sheet)
  public static bool Linha = false; // sheet numa linha so com bonecos no ar (pulo): ordem so pela esquerda->direita // forca o modo de especial (grade + efeitos) mesmo com fundo nao preto
  static int FundoCor = 0;
  // fundo do modo especial: preto (canal max <= 22) ou, se o fundo for colorido, perto da cor dos cantos
  static bool EhFundo(int p) {
    int fr = (FundoCor >> 16) & 255, fg = (FundoCor >> 8) & 255, fb = FundoCor & 255;
    if (fr + fg + fb < 45) return MaxC(p) <= 22;
    return Math.Abs(((p >> 16) & 255) - fr) <= 14 && Math.Abs(((p >> 8) & 255) - fg) <= 14 && Math.Abs((p & 255) - fb) <= 14;
  }

  // PNG ja transparente com contorno esbranquicado (sobra do fundo branco de onde veio): tira as
  // camadas de borda clara e sem cor. So perto do boneco (tem pixel escuro/colorido a ate 3 px):
  // faisca e brilho soltos dos efeitos ficam
  public static int BordaClara = 0;
  public static bool FundoBranco = true;   // "fundo-especial=0": nao tira mancha branca (nucleo branco de explosao)
  static void TirarBordaClara(int[] o, int W, int H, int voltas) {
    Func<int, bool> vazio = i => ((o[i] >> 24) & 255) < 20;
    Func<int, int> lum = p => (((p >> 16) & 255) + ((p >> 8) & 255) + (p & 255)) / 3;
    Func<int, int> sat = p => Math.Max((p >> 16) & 255, Math.Max((p >> 8) & 255, p & 255)) - Math.Min((p >> 16) & 255, Math.Min((p >> 8) & 255, p & 255));
    // 1) mancha de fundo branco que sobrou opaca (ex.: entre o braco e o corpo): todo branco/cinza
    //    bem claro ligado ao transparente sai junto (estampa da camiseta fica: ela nao encosta no vazio)
    // 0) "fora" = transparente ligado a borda da imagem. Furinho transparente dentro do boneco (letreiro,
    //    estrelas e cachorro da camiseta que vieram furados no PNG) volta a ser preenchido com a cor em volta
    var fora = new bool[W * H]; var ff = new Queue<int>();
    for (int x = 0; x < W; x++) foreach (int i in new[] { x, (H - 1) * W + x }) if (vazio(i) && !fora[i]) { fora[i] = true; ff.Enqueue(i); }
    for (int y = 0; y < H; y++) foreach (int i in new[] { y * W, y * W + W - 1 }) if (vazio(i) && !fora[i]) { fora[i] = true; ff.Enqueue(i); }
    while (ff.Count > 0) {
      int i = ff.Dequeue(); int x = i % W, y = i / W;
      foreach (int q in new[] { x > 0 ? i - 1 : -1, x < W - 1 ? i + 1 : -1, y > 0 ? i - W : -1, y < H - 1 ? i + W : -1 })
        if (q >= 0 && !fora[q] && vazio(q)) { fora[q] = true; ff.Enqueue(q); }
    }
    var visto = new bool[W * H]; var furo = new List<int>();
    for (int s0 = 0; s0 < W * H; s0++) {
      if (!vazio(s0) || fora[s0] || visto[s0]) continue;
      furo.Clear(); ff.Enqueue(s0); visto[s0] = true; long sr = 0, sg = 0, sb = 0; int nb = 0, nclaro = 0;
      while (ff.Count > 0) {
        int i = ff.Dequeue(); furo.Add(i); int x = i % W, y = i / W;
        foreach (int q in new[] { x > 0 ? i - 1 : -1, x < W - 1 ? i + 1 : -1, y > 0 ? i - W : -1, y < H - 1 ? i + W : -1 }) {
          if (q < 0) continue;
          if (vazio(q)) { if (!visto[q]) { visto[q] = true; ff.Enqueue(q); } }
          else { int p = o[q]; sr += (p >> 16) & 255; sg += (p >> 8) & 255; sb += p & 255; nb++; if (lum(p) >= 160) nclaro++; }
        }
      }
      // furo pequeno, ou maior com a borda clara (letreiro/estrela): preenche. Vao entre braco e corpo fica
      if (nb > 0 && (furo.Count <= 250 || (furo.Count <= 1500 && nclaro >= nb * 0.4))) {
        int cor = unchecked((int)0xFF000000) | ((int)(sr / nb) << 16) | ((int)(sg / nb) << 8) | (int)(sb / nb);
        foreach (int i in furo) o[i] = cor;
      }
    }
    // pixel meio transparente la dentro do boneco (longe do fora 2+ px): letreiro/estrela que veio meio apagado -> opaco
    var opaco = new List<int>();
    for (int y = 0; y < H; y++)
      for (int x = 0; x < W; x++) {
        int i = y * W + x, a = (o[i] >> 24) & 255;
        if (a < 20 || a >= 250) continue;
        bool pertoFora = false;
        for (int oy = -2; oy <= 2 && !pertoFora; oy++)
          for (int ox = -2; ox <= 2; ox++) {
            int nx = x + ox, ny = y + oy;
            if (nx < 0 || ny < 0 || nx >= W || ny >= H || fora[ny * W + nx]) { pertoFora = true; break; }
          }
        if (!pertoFora) opaco.Add(i);
      }
    foreach (int i in opaco) o[i] |= unchecked((int)0xFF000000);
    Func<int, bool> foraViz = i => { int x = i % W, y = i / W; return x == 0 || y == 0 || x == W - 1 || y == H - 1 || fora[i - 1] || fora[i + 1] || fora[i - W] || fora[i + W]; };
    Func<int, bool> branco = i => FundoBranco && ((o[i] >> 24) & 255) >= 20 && lum(o[i]) >= 165 && sat(o[i]) <= 35;
    var fila = new Queue<int>(); var vis = new bool[W * H];
    for (int i = 0; i < W * H; i++)
      if (branco(i) && foraViz(i)) { vis[i] = true; fila.Enqueue(i); }
    while (fila.Count > 0) {
      int i = fila.Dequeue(); int x = i % W, y = i / W;
      o[i] = 0;
      for (int oy = -1; oy <= 1; oy++)
        for (int ox = -1; ox <= 1; ox++) {
          int nx = x + ox, ny = y + oy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          int q = ny * W + nx;
          if (!vis[q] && branco(q)) { vis[q] = true; fila.Enqueue(q); }
        }
    }
    // 1b) bolsao de fundo branco preso entre braco e corpo / entre as pernas (nao encosta no fora):
    //     mancha clara grande que NAO esta cercada pela camiseta azul (letreiro, cachorro e estrelas estao) sai
    var comp = new List<int>(); var cq = new Queue<int>();
    for (int s0 = 0; s0 < W * H; s0++) {
      if (vis[s0] || !branco(s0)) continue;
      comp.Clear(); cq.Enqueue(s0); vis[s0] = true; int azul = 0, viz = 0;
      while (cq.Count > 0) {
        int i = cq.Dequeue(); comp.Add(i); int x = i % W, y = i / W;
        for (int oy = -1; oy <= 1; oy++)
          for (int ox = -1; ox <= 1; ox++) {
            int nx = x + ox, ny = y + oy;
            if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
            int q = ny * W + nx;
            if (branco(q)) { if (!vis[q]) { vis[q] = true; cq.Enqueue(q); } continue; }
            if (vazio(q)) continue;
            int p = o[q], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
            viz++; if (b > 90 && b > r + 40 && b > g + 30) azul++;
          }
      }
      // fundo branco de verdade e quase puro (lum ~240+); o branco do cachorro da estampa e acinzentado (~190)
      long somaLum = 0; foreach (int i in comp) somaLum += lum(o[i]);
      if (comp.Count >= 50 && azul < viz * 0.6 && somaLum >= 225L * comp.Count) foreach (int i in comp) o[i] = 0;
    }
    // 2) camadas de borda clara (meio transparente, mistura com o fundo)
    for (int v = 0; v < voltas; v++) {
      var tirar = new List<int>();
      for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
          int i = y * W + x, p = o[i];
          if (vazio(i) || lum(p) < 135 || sat(p) > 55) continue;
          bool borda = x == 0 || y == 0 || x == W - 1 || y == H - 1 || vazio(i - 1) || vazio(i + 1) || vazio(i - W) || vazio(i + W);
          if (!borda) continue;
          bool perto = false;
          for (int oy = -3; oy <= 3 && !perto; oy++)
            for (int ox = -3; ox <= 3; ox++) {
              int nx = x + ox, ny = y + oy;
              if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
              int q = o[ny * W + nx];
              if (((q >> 24) & 255) > 200 && (lum(q) < 90 || sat(q) > 70)) { perto = true; break; }
            }
          if (perto) tirar.Add(i);
        }
      foreach (int i in tirar) o[i] = 0;
    }
  }

  public static string Process(string inPath, string prefix, string previewPath, int tol, double scale) {
    int w, h;
    int[] px = Load(inPath, out w, out h);

    // cor de fundo = media dos 4 cantos
    long sr = 0, sg = 0, sb = 0; int n = 0; int cs = 12;
    int[,] corners = { { 0, 0 }, { w - cs, 0 }, { 0, h - cs }, { w - cs, h - cs } };
    for (int c = 0; c < 4; c++)
      for (int dy = 0; dy < cs; dy++)
        for (int dx = 0; dx < cs; dx++) {
          int p = px[(corners[c, 1] + dy) * w + corners[c, 0] + dx];
          sr += (p >> 16) & 255; sg += (p >> 8) & 255; sb += p & 255; n++;
        }
    int br = (int)(sr / n), bgc = (int)(sg / n), bb = (int)(sb / n);
    // sheet PNG ja transparente (cantos com alfa 0): a mascara e o proprio alfa
    long sa = 0; for (int c = 0; c < 4; c++) for (int dy = 0; dy < cs; dy++) for (int dx = 0; dx < cs; dx++) sa += (px[(corners[c, 1] + dy) * w + corners[c, 0] + dx] >> 24) & 255;
    bool alfa = sa / n < 10 && !Grade;

    // fundo preto = sheet de especial com efeitos (brilho, fogo, raio): modo proprio
    if (!alfa && ((br + bgc + bb < 45 && !SemModoPreto) || Grade)) { FundoCor = (br << 16) | (bgc << 8) | bb; return ProcessEscuro(px, w, h, prefix, previewPath, scale); }

    // mascara: o que nao e fundo
    var fg = new bool[w * h];
    int tol2 = tol * tol;
    for (int i = 0; i < px.Length; i++) {
      int p = px[i];
      int dr = ((p >> 16) & 255) - br, dg = ((p >> 8) & 255) - bgc, db = (p & 255) - bb;
      fg[i] = alfa ? ((p >> 24) & 255) >= 24 : dr * dr + dg * dg + db * db > tol2;
    }
    // "_furos=1": roupa preta no fundo preto — as dobras mais escuras da roupa ficavam com a cor do fundo
    // e viravam furos transparentes dentro do boneco. Furo fechado (sem ligar com a borda da sheet)
    // volta pro boneco, a nao ser que seja vao de verdade: grande e preto puro (entre braco e corpo, pernas)
    if (Furos && !alfa) {
      var fg0Furos = (bool[])fg.Clone();
      // risco fino que entra pela borda (linha da cintura, da boina, do tenis): fechamento pequeno
      // (engorda e afina de volta) so preenche fresta de ate ~2*FurosFechar px; vao largo continua
      int RF = FurosFechar;
      if (RF > 0) {
        Func<bool[], bool, bool[]> caixa = (m, todos) => {
          var s = new int[(w + 1) * (h + 1)];
          for (int y = 0; y < h; y++) { int lin = 0; for (int x = 0; x < w; x++) { lin += m[y * w + x] ? 1 : 0; s[(y + 1) * (w + 1) + x + 1] = s[y * (w + 1) + x + 1] + lin; } }
          var o = new bool[w * h];
          for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
            int ax = Math.Max(0, x - RF), ay = Math.Max(0, y - RF), bx = Math.Min(w, x + RF + 1), by = Math.Min(h, y + RF + 1);
            int c = s[by * (w + 1) + bx] - s[ay * (w + 1) + bx] - s[by * (w + 1) + ax] + s[ay * (w + 1) + ax];
            o[y * w + x] = todos ? c == (bx - ax) * (by - ay) : c > 0;
          }
          return o;
        };
        var fechado = caixa(caixa(fg, false), true);
        for (int i = 0; i < w * h; i++) if (fechado[i]) fg[i] = true;
      }
      var fora = new bool[w * h]; var fq2 = new int[w * h]; int fh = 0, ft = 0;
      for (int x = 0; x < w; x++) foreach (int i in new[] { x, (h - 1) * w + x }) if (!fg[i] && !fora[i]) { fora[i] = true; fq2[ft++] = i; }
      for (int y = 0; y < h; y++) foreach (int i in new[] { y * w, y * w + w - 1 }) if (!fg[i] && !fora[i]) { fora[i] = true; fq2[ft++] = i; }
      while (fh < ft) {
        int q = fq2[fh++]; int x = q % w, y = q / w;
        foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 })
          if (ni >= 0 && !fg[ni] && !fora[ni]) { fora[ni] = true; fq2[ft++] = ni; }
      }
      var visto = new bool[w * h]; var furo = new List<int>();
      for (int i = 0; i < w * h; i++) {
        if (fg[i] || fora[i] || visto[i]) continue;
        furo.Clear(); fh = 0; ft = 0; fq2[ft++] = i; visto[i] = true; long somaBrilho = 0;
        while (fh < ft) {
          int q = fq2[fh++]; furo.Add(q); int x = q % w, y = q / w;
          somaBrilho += Math.Max(Math.Abs(((px[q] >> 16) & 255) - br), Math.Max(Math.Abs(((px[q] >> 8) & 255) - bgc), Math.Abs((px[q] & 255) - bb)));
          foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 })
            if (ni >= 0 && !fg[ni] && !fora[ni] && !visto[ni]) { visto[ni] = true; fq2[ft++] = ni; }
        }
        bool vao = furo.Count >= FurosVao && somaBrilho < (long)FurosPreto * furo.Count;
        if (!vao) foreach (int q in furo) fg[q] = true;
      }
      // o que voltou pro boneco e ainda tem a cor do fundo (vao entre braco e corpo, fresta) fica preto
      // de sombra da roupa: em fundo cinza/branco/verde nao sobra mancha da cor do fundo dentro dele
      for (int i = 0; i < w * h; i++) {
        if (!fg[i] || fg0Furos[i]) continue;
        int p = px[i], dr = ((p >> 16) & 255) - br, dg2 = ((p >> 8) & 255) - bgc, db2 = (p & 255) - bb;
        if (dr * dr + dg2 * dg2 + db2 * db2 <= tol2) px[i] = unchecked((int)0xFF0C0C0C);
      }
    }
    var cabecaMask = new bool[w * h]; // faixa da cabeca de cada boneco (cabelo): buraco ali e cabelo, nao fundo
    // "_fechar=3": fecha furinhos de fundo dentro do contorno (cabelo preto no fundo preto)
    if (Fechar > 0) {
      // cada pedaco grande tem seu rotulo: o fechamento nao junta dois bonecos vizinhos
      int r = Fechar; var lb = new int[w * h]; var fq = new int[w * h]; int nl = 0;
      for (int i0 = 0; i0 < w * h; i0++) {
        if (!fg[i0] || lb[i0] != 0) continue;
        nl++; int fh = 0, ft = 0; fq[ft++] = i0; lb[i0] = nl;
        while (fh < ft) { int q = fq[fh++]; int qx = q % w, qy = q / w;
          for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) { int nx = qx + ox, ny = qy + oy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue; int ni = ny * w + nx;
            if (fg[ni] && lb[ni] == 0) { lb[ni] = nl; fq[ft++] = ni; } } }
        // pedaco pequeno (fio de cabelo solto, faisca): nao conta como dono
        if (ft < 200) for (int k = 0; k < ft; k++) lb[fq[k]] = -1;
      }
      // vazio cercado pelo MESMO boneco nas 4 direcoes, com vao de ate r px na linha e na coluna, vira boneco
      var lL = new int[w * h]; var dL = new int[w * h]; var lR = new int[w * h]; var dR = new int[w * h];
      var lU = new int[w * h]; var dU = new int[w * h]; var lD = new int[w * h]; var dD = new int[w * h];
      for (int y = 0; y < h; y++) {
        int lab = 0, d = 99999; for (int x = 0; x < w; x++) { int i = y * w + x; if (lb[i] != 0) { lab = lb[i]; d = 0; } else d++; lL[i] = lab; dL[i] = d; }
        lab = 0; d = 99999; for (int x = w - 1; x >= 0; x--) { int i = y * w + x; if (lb[i] != 0) { lab = lb[i]; d = 0; } else d++; lR[i] = lab; dR[i] = d; }
      }
      for (int x = 0; x < w; x++) {
        int lab = 0, d = 99999; for (int y = 0; y < h; y++) { int i = y * w + x; if (lb[i] != 0) { lab = lb[i]; d = 0; } else d++; lU[i] = lab; dU[i] = d; }
        lab = 0; d = 99999; for (int y = h - 1; y >= 0; y--) { int i = y * w + x; if (lb[i] != 0) { lab = lb[i]; d = 0; } else d++; lD[i] = lab; dD[i] = d; }
      }
      // topo de cada boneco (cabeca): fios pretos do cabelo iguais ao fundo -> basta fechar em cima/embaixo e um lado
      var topo = new int[nl + 1]; var base0 = new int[nl + 1];
      for (int k = 1; k <= nl; k++) { topo[k] = int.MaxValue; base0[k] = -1; }
      var tam = new int[nl + 1];
      for (int i = 0; i < w * h; i++) { int k = lb[i]; if (k > 0) { tam[k]++; int y = i / w; if (y < topo[k]) topo[k] = y; if (y > base0[k]) base0[k] = y; } }
      // vao maior que um furinho so fecha se a borda for cabelo (escuro e sem cor): entre braco e
      // rosto/corpo (pele, camiseta) o fundo preto fica transparente
      Func<int, bool> cabelo = q => { if (q < 0 || q >= w * h) return false; int p = px[q], cr = (p >> 16) & 255, cg = (p >> 8) & 255, cb = p & 255;
        int mx = Math.Max(cr, Math.Max(cg, cb)), mn = Math.Min(cr, Math.Min(cg, cb)); return mx < 80 && mx - mn < 28; };
      const int FURO = 5;
      for (int i = 0; i < w * h; i++) {
        if (fg[i]) continue; int L0 = lL[i], U0 = lU[i];
        bool cimaBaixo = dU[i] + dD[i] <= FURO || (cabelo(i - dU[i] * w) && cabelo(i + dD[i] * w));
        bool lados = dL[i] + dR[i] <= FURO || (cabelo(i - dL[i]) && cabelo(i + dR[i]));
        if (L0 > 0 && lR[i] == L0 && U0 == L0 && lD[i] == L0 && dL[i] + dR[i] <= r && dU[i] + dD[i] <= r && cimaBaixo && lados) { fg[i] = true; continue; }
        // cabeca: vao entre fios soltos com cabelo nos 4 lados (perto) vira cabelo
        { int Dq = lD[i];
          // (pontinho solto em cima = ruido do JPG no fundo preto: so fecha vao curto, senao vira bloco reto)
          if (Dq > 0 && lL[i] != 0 && lR[i] != 0 && U0 != 0 && dL[i] + dR[i] <= 30 && dU[i] + dD[i] <= (U0 == -1 ? 8 : 30)
              && cabelo(i - dL[i]) && cabelo(i + dR[i]) && cabelo(i - dU[i] * w) && cabelo(i + dD[i] * w)
              && i / w <= topo[Dq] + (base0[Dq] - topo[Dq]) * 0.22) { fg[i] = true; continue; } }
        // (a faixa preta pode separar o topo do cabelo do resto: o de cima pode ser outro pedaco)
        int D0 = lD[i];
        // na cabeca: vao na vertical com cabelo em cima e embaixo (faixa preta atravessando o cabelo)
        if (U0 != 0 && D0 > 0 && dU[i] + dD[i] <= r && lL[i] != 0 && lR[i] != 0 && dL[i] + dR[i] <= r && cabelo(i - dU[i] * w) && cabelo(i + dD[i] * w) && ((U0 == -1 && dU[i] + dD[i] <= 8) || U0 == D0 || (U0 > 0 && tam[U0] * 4 < tam[D0]))) {
          int y = i / w; if (y > topo[D0] + (base0[D0] - topo[D0]) * 0.22) continue;
          fg[i] = true;
        }
      }
      // "_cabelotol=6": cabelo preto no fundo preto (pixel igual ao fundo dentro do cabelo). Na cabeca
      // (quarto de cima de cada boneco) fecha o formato do cabelo: dilata e encolhe so a mascara do
      // que e cabelo (escuro e sem cor) por N px. Vaos entre fios viram cabelo; bolsao entre punho
      // e rosto nao (nao e cercado de cabelo)
      if (CabeloTol > 0) {
        int RC = CabeloTol;
        var band = new bool[w * h];
        // faixa da cabeca de cada boneco grande (linhas de cima ate 26% da altura, colunas do boneco)
        var x0 = new int[nl + 1]; var x1 = new int[nl + 1];
        for (int k = 1; k <= nl; k++) { x0[k] = int.MaxValue; x1[k] = -1; }
        for (int i = 0; i < w * h; i++) { int k = lb[i]; if (k > 0) { int x = i % w; if (x < x0[k]) x0[k] = x; if (x > x1[k]) x1[k] = x; } }
        for (int k = 1; k <= nl; k++) {
          if (tam[k] < 2000) continue;
          // deitado/caindo (CabeloTodo): a cabeca pode estar do lado ou embaixo -> faixa = boneco inteiro
          int yf = CabeloTodo ? base0[k] : (int)(topo[k] + (base0[k] - topo[k]) * 0.26);
          for (int y = Math.Max(0, topo[k] - RC - (int)((base0[k] - topo[k]) * 0.12)); y <= yf && y < h; y++)
            for (int x = Math.Max(0, x0[k] - RC); x <= Math.Min(w - 1, x1[k] + RC); x++) band[y * w + x] = true;
        }
        Array.Copy(band, cabecaMask, band.Length);
        var hm = new int[w * h];
        for (int i = 0; i < w * h; i++) hm[i] = band[i] && fg[i] && cabelo(i) ? 1 : 0;
        // soma em caixa (imagem integral)
        Func<int[], long[]> integral = m => { var s = new long[(w + 1) * (h + 1)];
          for (int y = 0; y < h; y++) { long lin = 0; for (int x = 0; x < w; x++) { lin += m[y * w + x]; s[(y + 1) * (w + 1) + x + 1] = s[y * (w + 1) + x + 1] + lin; } } return s; };
        Func<long[], int, int, long> caixa = (s, x, y) => { int ax = Math.Max(0, x - RC), ay = Math.Max(0, y - RC), bx2 = Math.Min(w, x + RC + 1), by2 = Math.Min(h, y + RC + 1);
          return s[by2 * (w + 1) + bx2] - s[ay * (w + 1) + bx2] - s[by2 * (w + 1) + ax] + s[ay * (w + 1) + ax]; };
        // so conta como cabelo onde tem bastante cabelo em volta (o cabelo e um bolo cheio de fios;
        // o contorno escuro do punho/camiseta e uma linha fina e nao fecha bolsao)
        var s0 = integral(hm); var area = (2 * RC + 1) * (2 * RC + 1); var core = new int[w * h];
        for (int i = 0; i < w * h; i++) core[i] = hm[i] == 1 && caixa(s0, i % w, i / w) * 100 >= area * CabeloDens ? 1 : 0;
        hm = core;
        var s1 = integral(hm); var nd = new int[w * h];
        for (int i = 0; i < w * h; i++) nd[i] = caixa(s1, i % w, i / w) > 0 ? 0 : 1;   // fora da dilatacao
        var s2 = integral(nd); var add = new bool[w * h];
        // boneco inteiro como faixa: buraco so conta como cabelo perto do miolo do cabelo (nao entre braco e corpo)
        if (CabeloTodo) for (int i = 0; i < w * h; i++) cabecaMask[i] = band[i] && nd[i] == 0;
        for (int i = 0; i < w * h; i++) { int x = i % w, y = i / w;   // perto da borda da imagem nao fecha (vazava ate a borda)
          if (band[i] && !fg[i] && x >= RC && y >= RC && x < w - RC && y < h - RC && caixa(s2, x, y) == 0) { fg[i] = true; add[i] = true; } }
        // borda de fora do cabelo: o fechamento tambem enchia o vao entre os cachos do contorno (cabelo
        // ficava liso/aparado). O que foi enchido a ate CabeloBorda px do fundo de fora volta a ser fundo;
        // so o miolo (buraco de dentro) continua cabelo
        if (CabeloBorda > 0) {
          var dist = new int[w * h]; var fq2 = new int[w * h]; int qh = 0, qt = 0;
          for (int i = 0; i < w * h; i++) dist[i] = -1;
          for (int x = 0; x < w; x++) foreach (int i in new[] { x, (h - 1) * w + x }) if (!fg[i] && dist[i] < 0) { dist[i] = 0; fq2[qt++] = i; }
          for (int y = 0; y < h; y++) foreach (int i in new[] { y * w, y * w + w - 1 }) if (!fg[i] && dist[i] < 0) { dist[i] = 0; fq2[qt++] = i; }
          while (qh < qt) { int q = fq2[qh++]; int x = q % w, y = q / w;   // fundo de fora (ligado a borda da imagem)
            foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 })
              if (ni >= 0 && !fg[ni] && dist[ni] < 0) { dist[ni] = 0; fq2[qt++] = ni; } }
          qh = 0;
          while (qh < qt) { int q = fq2[qh++]; if (dist[q] >= CabeloBorda) continue; int x = q % w, y = q / w;
            foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 })
              if (ni >= 0 && add[ni] && dist[ni] < 0) { dist[ni] = dist[q] + 1; fq2[qt++] = ni; } }
          for (int i = 0; i < w * h; i++) if (add[i] && dist[i] > 0) { fg[i] = false; cabecaMask[i] = false; }
        }
      }    }
    // sombra do chao (cinza neutro, mais escuro que o fundo). So e tirada na faixa de baixo de
    // cada boneco (depois dos componentes): assim o cinza da roupa nao e comido junto
    int bgLum = (br + bgc + bb) / 3;
    Func<int, bool> cinzaSombra = i => {
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
      int mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b));
      return mx - mn <= 16 && mn >= 62 && mx <= bgLum + 12;
    };
    // 1a passada: espalha do fundo por cinza de sombra (separa bonecos ligados pela sombra)
    var fg0 = (bool[])fg.Clone();
    var comido = new bool[w * h];
    if (Sombra) {
      var reach = new bool[w * h]; var qq = new int[w * h]; int h0 = 0, t0 = 0;
      Func<int, bool> fundoOuSombra = i => !fg[i] || cinzaSombra(i);
      for (int x = 0; x < w; x++) foreach (int i in new[] { x, (h - 1) * w + x }) if (!reach[i] && fundoOuSombra(i)) { reach[i] = true; qq[t0++] = i; }
      for (int y = 0; y < h; y++) foreach (int i in new[] { y * w, y * w + w - 1 }) if (!reach[i] && fundoOuSombra(i)) { reach[i] = true; qq[t0++] = i; }
      while (h0 < t0) {
        int q = qq[h0++]; int x = q % w, y = q / w;
        // 4 vizinhos: o fundo nao vaza pela quina de um contorno de 1 pixel
        foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 })
          if (ni >= 0 && !reach[ni] && fundoOuSombra(ni)) { reach[ni] = true; qq[t0++] = ni; }
      }
      for (int i = 0; i < fg.Length; i++) { comido[i] = fg[i] && reach[i]; fg[i] = fg[i] && !reach[i]; }
      // buracos fechados (cor perto do fundo, mas sem ligar com a borda): so viram transparentes se
      // forem fundo de verdade (grandes e com a cor do fundo, ex.: entre o braco e o corpo).
      // Brilho do rosto, estampa e tatuagem (pequenos ou de outra cor) voltam pro boneco
      var vb = new bool[w * h]; var lista = new List<int>();
      for (int i = 0; i < px.Length; i++) {
        if (fg[i] || reach[i] || vb[i]) continue;
        lista.Clear(); h0 = 0; t0 = 0; qq[t0++] = i; vb[i] = true; double soma = 0;
        while (h0 < t0) {
          int q = qq[h0++]; lista.Add(q); int x = q % w, y = q / w;
          int dr = ((px[q] >> 16) & 255) - br, dg = ((px[q] >> 8) & 255) - bgc, db = (px[q] & 255) - bb;
          soma += Math.Sqrt(dr * dr + dg * dg + db * db);
          foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 })
            if (ni >= 0 && !fg[ni] && !reach[ni] && !vb[ni]) { vb[ni] = true; qq[t0++] = ni; }
        }
        bool fundoDeVerdade = lista.Count >= 400 || (lista.Count >= BuracoMin && soma / lista.Count < BuracoTol);
        // buraco cercado de cabelo (escuro e sem cor) e cabelo, nao fundo: volta pro boneco
        if (fundoDeVerdade && lista.Count < 400) { int nc = 0; foreach (int q in lista) if (cabecaMask[q]) nc++; if (nc * 2 > lista.Count) fundoDeVerdade = false; }
        if (BuracoCabelo && fundoDeVerdade && lista.Count < 400) {
          int borda = 0, escura = 0;
          foreach (int q in lista) { int x = q % w, y = q / w;
            foreach (int ni in new[] { x > 0 ? q - 1 : -1, x < w - 1 ? q + 1 : -1, y > 0 ? q - w : -1, y < h - 1 ? q + w : -1 }) {
              if (ni < 0 || !fg[ni]) continue; borda++;
              int r2 = (px[ni] >> 16) & 255, g2 = (px[ni] >> 8) & 255, b2 = px[ni] & 255;
              int mx2 = Math.Max(r2, Math.Max(g2, b2)), mn2 = Math.Min(r2, Math.Min(g2, b2));
              if (mx2 < 80 && mx2 - mn2 < 28) escura++; } }
          if (borda > 0 && escura * 10 >= borda * 7) fundoDeVerdade = false;
        }
        if (!fundoDeVerdade) foreach (int q in lista) fg[q] = true;
      }
    }

    // componentes conectados (8 vizinhos)
    var label = new int[w * h];
    var queue = new int[w * h];
    var comps = new List<Comp>();
    for (int i = 0; i < px.Length; i++) {
      if (!fg[i] || label[i] != 0) continue;
      var comp = new Comp();
      int id = comps.Count + 1;
      int qh = 0, qt = 0;
      queue[qt++] = i; label[i] = id;
      while (qh < qt) {
        int q = queue[qh++];
        int x = q % w, y = q / w;
        comp.Pix.Add(q);
        if (x < comp.MinX) comp.MinX = x; if (x > comp.MaxX) comp.MaxX = x;
        if (y < comp.MinY) comp.MinY = y; if (y > comp.MaxY) comp.MaxY = y;
        for (int oy = -1; oy <= 1; oy++)
          for (int ox = -1; ox <= 1; ox++) {
            int nx = x + ox, ny = y + oy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
            int ni = ny * w + nx;
            if (fg[ni] && label[ni] == 0) { label[ni] = id; queue[qt++] = ni; }
          }
      }
      comps.Add(comp);
    }

    if (Sombra) {
      int maior = 0; foreach (var c in comps) maior = Math.Max(maior, c.Pix.Count);
      var limpos = new List<Comp>();
      foreach (var c in comps) {
        // pedaco que e quase todo sombra (elipse solta embaixo de quadro no ar): fora
        int ns = 0; foreach (int p in c.Pix) if (cinzaSombra(p)) ns++;
        if (ns >= c.Pix.Count * 0.7) { foreach (int p in c.Pix) fg[p] = false; continue; }
        limpos.Add(c);
        if (c.Pix.Count < maior * 0.15) continue;
        // a 1a passada come cinza da roupa (estampa do short etc.) quando o contorno tem falha:
        // devolve o que foi comido dentro do boneco, acima da faixa do pe (sombra so fica embaixo)
        int y0 = c.MaxY - Math.Max(24, (int)((c.MaxY - c.MinY) * 0.12));
        int id = label[c.Pix[0]];
        // cada mancha comida so volta se for mais cercada de boneco do que de fundo
        // (risco de movimento solto no fundo fica de fora)
        var mancha = new List<int>(); var qm = new Queue<int>();
        for (int y = c.MinY; y < y0; y++)
          for (int x = c.MinX; x <= c.MaxX; x++) {
            int p0 = y * w + x;
            if (!comido[p0] || label[p0] != 0) continue;
            mancha.Clear(); qm.Enqueue(p0); label[p0] = -1; int viz = 0, fundo = 0;
            while (qm.Count > 0) {
              int q = qm.Dequeue(); mancha.Add(q); int qx = q % w, qy = q / w;
              foreach (int ni in new[] { qx > 0 ? q - 1 : -1, qx < w - 1 ? q + 1 : -1, qy > 0 ? q - w : -1, qy < h - 1 ? q + w : -1 }) {
                if (ni < 0) continue;
                int nx = ni % w, ny = ni / w;
                if (comido[ni] && label[ni] == 0 && nx >= c.MinX && nx <= c.MaxX && ny >= c.MinY && ny < y0) { label[ni] = -1; qm.Enqueue(ni); }
                else if (label[ni] == id) viz++;
                else if (!fg0[ni]) fundo++;
              }
            }
            bool volta = viz > fundo;
            foreach (int q in mancha) { if (volta) { fg[q] = true; label[q] = id; c.Pix.Add(q); } else label[q] = 0; }
            // marca pra nao visitar de novo
            if (!volta) foreach (int q in mancha) comido[q] = false;
          }
      }
      comps = limpos;
    }

    // "_juntar=1": pedacos empilhados na mesma coluna da sheet sao o mesmo boneco (roupa preta no
    // fundo preto: a linha escura da cintura/braco separa camisa e bermuda em pedacos diferentes)
    if (Juntar) {
      // so pedacos grandes (camisa, bermuda, braco): farelo do quadro vizinho no corte nao gruda
      int maiorPedaco = 0; foreach (var c in comps) maiorPedaco = Math.Max(maiorPedaco, c.Pix.Count);
      int minJuntar = maiorPedaco / 40;
      bool mudou = true;
      while (mudou) {
        mudou = false;
        for (int i = 0; i < comps.Count && !mudou; i++) for (int j = i + 1; j < comps.Count && !mudou; j++) {
          Comp a = comps[i], b = comps[j];
          if (a.Pix.Count < minJuntar || b.Pix.Count < minJuntar) continue;
          int ov = Math.Min(a.MaxX, b.MaxX) - Math.Max(a.MinX, b.MinX);
          int menor = Math.Min(a.MaxX - a.MinX, b.MaxX - b.MinX);
          if (ov > 0 && ov >= menor * JuntarFracao) {
            a.Pix.AddRange(b.Pix);
            a.MinX = Math.Min(a.MinX, b.MinX); a.MaxX = Math.Max(a.MaxX, b.MaxX);
            a.MinY = Math.Min(a.MinY, b.MinY); a.MaxY = Math.Max(a.MaxY, b.MaxY);
            comps.RemoveAt(j); mudou = true;
          }
        }
      }
    }
    // "juntarperto-X=30": pedaço perto de outro (até N px de vão na horizontal, na mesma altura) vira um
    // boneco só (efeito solto na frente da mão: esfera, águia). Os quadros da receita ficam a 40 px
    if (JuntarPerto > 0) {
      bool mudou = true;
      while (mudou) {
        mudou = false;
        for (int i = 0; i < comps.Count && !mudou; i++) for (int j = i + 1; j < comps.Count && !mudou; j++) {
          Comp a = comps[i], b = comps[j];
          int vaoX = Math.Max(a.MinX, b.MinX) - Math.Min(a.MaxX, b.MaxX);
          int cruzaY = Math.Min(a.MaxY, b.MaxY) - Math.Max(a.MinY, b.MinY);
          if (vaoX <= JuntarPerto && cruzaY > 0) {
            a.Pix.AddRange(b.Pix);
            a.MinX = Math.Min(a.MinX, b.MinX); a.MaxX = Math.Max(a.MaxX, b.MaxX);
            a.MinY = Math.Min(a.MinY, b.MinY); a.MaxY = Math.Max(a.MaxY, b.MaxY);
            comps.RemoveAt(j); mudou = true;
          }
        }
      }
    }
    int maxArea = 0;
    foreach (var c in comps) if (c.Pix.Count > maxArea) maxArea = c.Pix.Count;
    var frames = new List<Comp>();
    var small = new List<Comp>();
    foreach (var c in comps) {
      if (c.Pix.Count >= maxArea * 0.15) frames.Add(c);
      else if (c.Pix.Count >= 15) small.Add(c);
    }
    // bonecos encostados na sheet: se informado quantos quadros sao, corta o mais largo
    // na coluna com menos pixels (o "vale" entre os dois) ate bater o numero
    while (Esperado > 0 && frames.Count < Esperado) {
      Comp big = frames[0];
      foreach (var f in frames) if (f.MaxX - f.MinX > big.MaxX - big.MinX) big = f;
      int bw = big.MaxX - big.MinX + 1;
      var col = new int[bw];
      foreach (int p in big.Pix) col[p % w - big.MinX]++;
      int cut = -1, best = int.MaxValue;
      for (int x = bw / 4; x < bw * 3 / 4; x++) if (col[x] < best) { best = col[x]; cut = x + big.MinX; }
      if (cut < 0) break;
      var a = new Comp(); var b = new Comp();
      foreach (int p in big.Pix) {
        var c = p % w < cut ? a : b; int x = p % w, y = p / w;
        c.Pix.Add(p);
        if (x < c.MinX) c.MinX = x; if (x > c.MaxX) c.MaxX = x;
        if (y < c.MinY) c.MinY = y; if (y > c.MaxY) c.MaxY = y;
      }
      frames.Remove(big); frames.Add(a); frames.Add(b);
    }

    // ordem de leitura: linha por linha (sheet em grade), da esquerda pra direita
    int hMax = 0; foreach (var f in frames) hMax = Math.Max(hMax, f.MaxY - f.MinY);
    frames.Sort((a, b) => {
      int ca = (a.MinY + a.MaxY) / 2, cb = (b.MinY + b.MaxY) / 2;
      if (!Linha && Math.Abs(ca - cb) > hMax / 2) return ca.CompareTo(cb);
      return (a.MinX + a.MaxX).CompareTo(b.MinX + b.MaxX);
    });

    // pedacinhos soltos vao pro boneco mais proximo
    int lost = 0;
    foreach (var s in small) {
      // fundo preto: pedacinho solto quase preto e ruido do JPG, nao gruda no boneco
      if (Fechar > 0) { long sm = 0; foreach (int p in s.Pix) sm += MaxC(px[p]); if (sm / s.Pix.Count < 38) { lost++; continue; } }
      int cx = (s.MinX + s.MaxX) / 2, cy = (s.MinY + s.MaxY) / 2;
      Comp best = null; int bestD = int.MaxValue;
      foreach (var f in frames) {
        int dx = cx < f.MinX ? f.MinX - cx : (cx > f.MaxX ? cx - f.MaxX : 0);
        int dy = cy < f.MinY ? f.MinY - cy : (cy > f.MaxY ? cy - f.MaxY : 0);
        if (dx + dy < bestD) { bestD = dx + dy; best = f; }
      }
      // pedaco inteiro abaixo do pe do boneco = numero/legenda da sheet: descarta
      if (best != null && Sombra && s.MinY > best.MaxY) { lost++; continue; }
      if (SemSoltos) { lost++; continue; }
      if (best != null && bestD <= (Sombra ? 24 : 12)) {
        best.Pix.AddRange(s.Pix);
        if (s.MinX < best.MinX) best.MinX = s.MinX; if (s.MaxX > best.MaxX) best.MaxX = s.MaxX;
        if (s.MinY < best.MinY) best.MinY = s.MinY; if (s.MaxY > best.MaxY) best.MaxY = s.MaxY;
      } else lost++;
    }

    // ancora = centro dos pes (8% de baixo do boneco)
    var anchor = new int[frames.Count];
    int L = 0, R = 0, H = 0;
    for (int k = 0; k < frames.Count; k++) {
      var f = frames[k];
      int band = f.MaxY - (int)((f.MaxY - f.MinY) * 0.08);
      long sx = 0; int cnt = 0;
      // no ar (pulo, mortal, golpe aereo): ancora no meio do tronco/cabeca (40% de cima), senao
      // o quadro com a perna esticada fica com a ancora no pe e o corpo "pula" pro lado
      if (Tronco) { int topo = f.MinY + (int)((f.MaxY - f.MinY) * 0.4); foreach (int p in f.Pix) if (p / w <= topo) { sx += p % w; cnt++; } }
      // quadril: meio do corpo (faixa de 40% a 70% da altura) â€” base que abre e fecha nao faz o corpo pular
      else if (Quadril) { int a = f.MinY + (int)((f.MaxY - f.MinY) * 0.4), b2 = f.MinY + (int)((f.MaxY - f.MinY) * 0.7); foreach (int p in f.Pix) { int py = p / w; if (py >= a && py <= b2) { sx += p % w; cnt++; } } }
      else foreach (int p in f.Pix) if (p / w >= band) { sx += p % w; cnt++; }
      anchor[k] = cnt > 0 ? (int)(sx / cnt) : (f.MinX + f.MaxX) / 2;
      L = Math.Max(L, anchor[k] - f.MinX);
      R = Math.Max(R, f.MaxX - anchor[k]);
      H = Math.Max(H, f.MaxY - f.MinY + 1);
    }
    int W = L + R + 1;
    int SW = Math.Max(1, (int)Math.Round(W * scale)), SH = Math.Max(1, (int)Math.Round(H * scale));
    int SL = (int)Math.Round(L * scale);

    var log = new StringBuilder();
    log.AppendFormat("{0} frames | escala {1:0.00} | quadro {2}x{3} | alturas:", frames.Count, scale, SW, SH);
    var outs = new List<int[]>();
    for (int k = 0; k < frames.Count; k++) {
      var f = frames[k];
      var o = new int[W * H];
      foreach (int p in f.Pix) {
        int x = p % w, y = p / w;
        int cor = alfa ? px[p] : px[p] | unchecked((int)0xFF000000);
        // contorno: pixel misturado com o fundo vira semi-transparente e perde o cinza (sem aureola clara)
        // fundo preto: o contorno escuro e o cabelo sao pretos de verdade, nao mistura com o fundo
        // (desmisturar clareava e deixava meio transparente -> cabelo e contorno cinza no cenario claro)
        if (Sombra && br + bgc + bb >= 60 && ((x > 0 && !fg[p - 1]) || (x < w - 1 && !fg[p + 1]) || (y > 0 && !fg[p - w]) || (y < h - 1 && !fg[p + w])))
          cor = Desmisturar(px, w, h, fg, p, br, bgc, bb);
        // nevoa: fumaca clara e neutra (brilho perto do fundo) fica transparente aos poucos e perde
        // o cinza do fundo; a estampa branca (mais clara que o fundo) nao entra
        if (Nevoa && cor != 0) {
          int r0 = (cor >> 16) & 255, g0 = (cor >> 8) & 255, b0 = cor & 255;
          int mx = Math.Max(r0, Math.Max(g0, b0)), mn = Math.Min(r0, Math.Min(g0, b0)), lum = (r0 + g0 + b0) / 3;
          if (mx - mn <= 30 && lum >= 135 && lum <= 214) {
            int dr = r0 - br, dg = g0 - bgc, db = b0 - bb;
            double dd = Math.Sqrt(dr * dr + dg * dg + db * db), a = Math.Max(0, Math.Min(1, (dd - 10) / 70.0));
            if (a < 0.08) continue;
            int nr = Math.Max(0, Math.Min(255, (int)(br + dr / a))), ng = Math.Max(0, Math.Min(255, (int)(bgc + dg / a))), nb = Math.Max(0, Math.Min(255, (int)(bb + db / a)));
            int a0 = (cor >> 24) & 255;
            cor = ((int)(a * a0) << 24) | (nr << 16) | (ng << 8) | nb;
          }
        }
        if (cor == 0) continue;
        o[(y - f.MaxY + H - 1) * W + (x - anchor[k] + L)] = cor;
      }
      if (Rebarba != null && Rebarba.Contains(k)) TirarRebarbas(o, W, H);
      if (Limpar) LimparFundoBranco(o, W, H);
      if (Clarao > 0) TirarClarao(o, W, H, Clarao);
      if (alfa && BordaClara > 0) TirarBordaClara(o, W, H, BordaClara);
      // sheet com bonecos pequenos (aumentar 2x ou mais): pixel duro, sem borrar
      using (var b = ToBitmap(o, W, H))
      using (var sbmp = scale >= 2 ? ResizeNearest(b, SW, SH) : Resize(b, SW, SH)) {
        sbmp.Save(string.Format("{0}_{1:00}.png", prefix, k + 1), ImageFormat.Png);
        outs.Add(Pixels(sbmp));
      }
      log.Append(" " + (int)Math.Round((f.MaxY - f.MinY + 1) * scale));
    }
    if (lost > 0) log.AppendFormat(" | {0} pedacos descartados", lost);
    LastW = SW; LastH = SH; LastAX = SL; LastAY = SH - 1; LastN = frames.Count;

    // previa: frames lado a lado em fundo cinza, linha do chao e linha da ancora
    if (frames.Count > 0) {
      int gap = 16, PW = frames.Count * SW + (frames.Count + 1) * gap, PH = SH + 2 * gap;
      var pv = new int[PW * PH];
      for (int i = 0; i < pv.Length; i++) pv[i] = unchecked((int)0xFF6E6E6E);
      for (int k = 0; k < outs.Count; k++) {
        int ox0 = gap + k * (SW + gap);
        for (int y = gap; y < gap + SH; y++) pv[y * PW + ox0 + SL] = unchecked((int)0xFF00C8FF);
        Blend(pv, PW, outs[k], SW, SH, ox0, gap);
      }
      for (int x = 0; x < PW; x++) pv[(gap + SH) * PW + x] = unchecked((int)0xFFFF3030);
      using (var b = ToBitmap(pv, PW, PH)) b.Save(previewPath, ImageFormat.Png);
    }
    return log.ToString();
  }

  // pixel da borda = mistura de "cor do boneco" com o fundo. A cor do boneco e estimada pelo
  // vizinho de dentro mais longe do fundo; alfa = quanto da cor do boneco tem no pixel
  static int Desmisturar(int[] px, int w, int h, bool[] fg, int p, int br, int bg, int bb) {
    int x0 = p % w, y0 = p / w;
    Func<int, double> dist = q => {
      int dr = ((px[q] >> 16) & 255) - br, dg = ((px[q] >> 8) & 255) - bg, db = (px[q] & 255) - bb;
      return Math.Sqrt(dr * dr + dg * dg + db * db);
    };
    double d = dist(p), dRef = d;
    for (int oy = -2; oy <= 2; oy++) for (int ox = -2; ox <= 2; ox++) {
      int nx = x0 + ox, ny = y0 + oy;
      if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
      int q = ny * w + nx; if (fg[q]) dRef = Math.Max(dRef, dist(q));
    }
    double a = dRef > 0 ? d / dRef : 1;
    if (a >= 0.92) return px[p] | unchecked((int)0xFF000000);
    if (a < 0.2) return 0;
    int r = (int)Math.Round(br + ((((px[p] >> 16) & 255) - br) / a)), g = (int)Math.Round(bg + ((((px[p] >> 8) & 255) - bg) / a)), b = (int)Math.Round(bb + (((px[p] & 255) - bb) / a));
    r = Math.Max(0, Math.Min(255, r)); g = Math.Max(0, Math.Min(255, g)); b = Math.Max(0, Math.Min(255, b));
    return ((int)Math.Round(a * 255) << 24) | (r << 16) | (g << 8) | b;
  }

  // ---------- modo fundo preto (especiais com efeitos) ----------
  // - fundo = preto ligado a borda da imagem (a camisa preta, cercada pelo contorno, fica)
  // - brilho roxo/branco perto do preto vira semi-transparente (some suave)
  // - quadros separados por grade (linhas e colunas vazias), nao por pedaco
  // - ancora = bota (pixels marrons mais baixos), pq o fogo cobre o chao
  static int MaxC(int p) { return Math.Max((p >> 16) & 255, Math.Max((p >> 8) & 255, p & 255)); }

  static List<int[]> Runs(int[] cnt, int min, int gapMin) {
    var r = new List<int[]>(); int s = -1, lastOn = -1000;
    for (int i = 0; i < cnt.Length; i++) {
      if (cnt[i] >= min) {
        if (s < 0) s = i;
        else if (i - lastOn > gapMin) { r.Add(new[] { s, lastOn }); s = i; }
        lastOn = i;
      }
    }
    if (s >= 0) r.Add(new[] { s, lastOn });
    return r;
  }

  static string ProcessEscuro(int[] px, int w, int h, string prefix, string previewPath, double scale) {
    int T = Math.Max(22, MaxC(FundoCor) + 6); bool escuro = MaxC(FundoCor) < 20;
    var bg = new bool[w * h];
    var queue = new int[w * h]; int qh = 0, qt = 0;
    for (int x = 0; x < w; x++) { queue[qt++] = x; queue[qt++] = (h - 1) * w + x; }
    for (int y = 0; y < h; y++) { queue[qt++] = y * w; queue[qt++] = y * w + w - 1; }
    int q0 = qt; qt = 0;
    for (int i = 0; i < q0; i++) { int p = queue[i]; if (!bg[p] && EhFundo(px[p])) { bg[p] = true; queue[qt++] = p; } }
    while (qh < qt) {
      int q = queue[qh++]; int x = q % w, y = q / w;
      for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
        int nx = x + ox, ny = y + oy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        int ni = ny * w + nx;
        if (!bg[ni] && EhFundo(px[ni])) { bg[ni] = true; queue[qt++] = ni; }
      }
    }
    // buracos pretos fechados (ex.: dentro da curva do dragao): preto puro em area grande vira fundo
    // (a camisa e o cabelo sao cinza-escuro, mais claros que isso, e ficam)
    var vis = new bool[w * h];
    var comp = new List<int>();
    for (int i = 0; i < px.Length; i++) {
      if (bg[i] || vis[i] || (escuro ? MaxC(px[i]) > 12 : !EhFundo(px[i]))) continue;
      comp.Clear(); qh = 0; qt = 0; queue[qt++] = i; vis[i] = true;
      while (qh < qt) {
        int q = queue[qh++]; comp.Add(q); int x = q % w, y = q / w;
        for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
          int nx = x + ox, ny = y + oy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          int ni = ny * w + nx;
          if (!bg[ni] && !vis[ni] && (escuro ? MaxC(px[ni]) <= T : EhFundo(px[ni]))) { vis[ni] = true; queue[qt++] = ni; }
        }
      }
      if (comp.Count >= 150) foreach (int q in comp) bg[q] = true;
    }

    // alfa: fundo 0; brilho roxo escuro vira transparente aos poucos
    var a = new int[w * h];
    for (int i = 0; i < px.Length; i++) {
      if (bg[i]) continue;
      int p = px[i], r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255, m = MaxC(p);
      bool roxo = b >= r && b > g + 10;
      a[i] = (roxo && m < 110) ? Math.Max(0, Math.Min(255, (m - T) * 255 / (110 - T))) : 255;
    }

    // grade: linhas de quadros, depois colunas dentro de cada linha
    var rowCnt = new int[h];
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) if (a[y * w + x] > 40 && MaxC(px[y * w + x]) > 60) rowCnt[y]++;
    // linhas quase vazias (so ponta de fogo encostando) contam como separacao
    var rows = Runs(rowCnt, 20, 3);
    rows.RemoveAll(r => r[1] - r[0] < 40);
    var boxes = new List<int[]>();
    foreach (var r in rows) {
      var colCnt = new int[w];
      for (int y = r[0]; y <= r[1]; y++) for (int x = 0; x < w; x++) if (a[y * w + x] > 40 && MaxC(px[y * w + x]) > 60) colCnt[x]++;
      var cols = Runs(colCnt, 2, 6);
      foreach (var c in cols) if (c[1] - c[0] >= 60) boxes.Add(new[] { c[0], r[0], c[1], r[1] });
    }

    // ancora pela bota em cada quadro
    int n = boxes.Count; var ax = new int[n]; var ay = new int[n];
    int L = 0, R = 0, U = 0, D = 0;
    for (int k = 0; k < n; k++) {
      var bx = boxes[k]; int foot = -1;
      for (int y = bx[3]; y >= bx[1] && foot < 0; y--)
        for (int x = bx[0]; x <= bx[2]; x++) if (Bota(px[y * w + x]) && ContaBota(px, w, x, y) >= 6) { foot = y; break; }
      long sx = 0; int c = 0;
      // bota nao achada (ou achou mao/braco bem acima do chao): usa o pe do quadro
      if (foot < 0 || bx[3] - foot > (bx[3] - bx[1]) / 4) foot = -1;
      else
        for (int y = Math.Max(bx[1], foot - 22); y <= foot; y++)
          for (int x = bx[0]; x <= bx[2]; x++) if (Bota(px[y * w + x])) { sx += x; c++; }
      if (foot < 0) foot = bx[3] - 6;
      // sem bota marrom (tenis branco): "_quadril"/"tronco-X" ancoram no meio do corpo, chao = pe mais baixo
      if (c == 0 && (Quadril || Tronco)) {
        foot = bx[3];
        int ya = bx[1] + (int)((bx[3] - bx[1]) * (Tronco ? 0.0 : 0.4)), yb = bx[1] + (int)((bx[3] - bx[1]) * (Tronco ? 0.4 : 0.7));
        for (int y = ya; y <= yb; y++) for (int x = bx[0]; x <= bx[2]; x++) if (a[y * w + x] > 40) { sx += x; c++; }
      }
      ax[k] = c > 0 ? (int)(sx / c) : (bx[0] + bx[2]) / 2; ay[k] = foot;
      L = Math.Max(L, ax[k] - bx[0]); R = Math.Max(R, bx[2] - ax[k]);
      U = Math.Max(U, foot - bx[1]); D = Math.Max(D, bx[3] - foot);
    }
    int W = L + R + 1, H = U + D + 1;
    int SW = Math.Max(1, (int)Math.Round(W * scale)), SH = Math.Max(1, (int)Math.Round(H * scale));
    var log = new StringBuilder();
    log.AppendFormat("{0} frames (fundo preto) | escala {1:0.00} | quadro {2}x{3}", n, scale, SW, SH);
    var outs = new List<int[]>();
    for (int k = 0; k < n; k++) {
      var bx = boxes[k]; var o = new int[W * H];
      for (int y = bx[1]; y <= bx[3]; y++)
        for (int x = bx[0]; x <= bx[2]; x++) {
          int i = y * w + x; if (a[i] == 0) continue;
          int oy = y - ay[k] + U, ox = x - ax[k] + L;
          o[oy * W + ox] = (px[i] & 0xFFFFFF) | (a[i] << 24);
        }
      using (var b = ToBitmap(o, W, H))
      using (var sbmp = scale > 1 ? ResizeNearest(b, SW, SH) : Resize(b, SW, SH)) {
        sbmp.Save(string.Format("{0}_{1:00}.png", prefix, k + 1), ImageFormat.Png);
        outs.Add(Pixels(sbmp));
      }
    }
    LastW = SW; LastH = SH; LastAX = (int)Math.Round(L * scale); LastAY = (int)Math.Round(U * scale); LastN = n;

    if (n > 0) {
      int gap = 16, cols = Math.Min(n, 4), lin = (n + cols - 1) / cols;
      int PW = cols * SW + (cols + 1) * gap, PH = lin * (SH + gap) + gap;
      var pv = new int[PW * PH];
      for (int i = 0; i < pv.Length; i++) pv[i] = unchecked((int)0xFF2A2A33);
      for (int k = 0; k < n; k++) {
        int ox0 = gap + (k % cols) * (SW + gap), oy0 = gap + (k / cols) * (SH + gap);
        Blend(pv, PW, outs[k], SW, SH, ox0, oy0);
        for (int x = ox0; x < ox0 + SW; x++) pv[(oy0 + LastAY) * PW + x] = unchecked((int)0xFFFF3030);
        for (int y = oy0; y < oy0 + SH; y++) pv[y * PW + ox0 + LastAX] = unchecked((int)0xFF00C8FF);
      }
      using (var b = ToBitmap(pv, PW, PH)) b.Save(previewPath, ImageFormat.Png);
    }
    return log.ToString();
  }

  // cor de bota/couro (marrom claro): vermelho > verde > azul, bem menos azul
  static bool Bota(int p) {
    int r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
    return r > 90 && g > b && r - b > 45;
  }
  static int ContaBota(int[] px, int w, int x0, int y) {
    int c = 0; for (int x = x0; x < Math.Min(w, x0 + 12); x++) if (Bota(px[y * w + x])) c++; return c;
  }

  static Bitmap ResizeNearest(Bitmap src, int w, int h) {
    var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    using (var g = Graphics.FromImage(dst)) {
      g.InterpolationMode = InterpolationMode.NearestNeighbor;
      g.PixelOffsetMode = PixelOffsetMode.Half;
      g.CompositingMode = CompositingMode.SourceCopy;
      g.DrawImage(src, new Rectangle(0, 0, w, h), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel);
    }
    return dst;
  }

  static void Blend(int[] dst, int DW, int[] src, int sw, int sh, int ox, int oy) {
    for (int y = 0; y < sh; y++)
      for (int x = 0; x < sw; x++) {
        int v = src[y * sw + x]; int a = (v >> 24) & 255;
        if (a == 0) continue;
        int di = (y + oy) * DW + x + ox; int d = dst[di];
        int r = (((v >> 16) & 255) * a + ((d >> 16) & 255) * (255 - a)) / 255;
        int g = (((v >> 8) & 255) * a + ((d >> 8) & 255) * (255 - a)) / 255;
        int b = ((v & 255) * a + (d & 255) * (255 - a)) / 255;
        dst[di] = unchecked((int)0xFF000000) | (r << 16) | (g << 8) | b;
      }
  }

  // comparativo: 1o frame de cada animacao lado a lado no mesmo chao
  public static void Lineup(string[] paths, string outPath, int guide) {
    var imgs = new List<int[]>(); var ws = new List<int>(); var hs = new List<int>();
    int PW = 16, PH = 0;
    foreach (var p in paths) {
      using (var b = new Bitmap(p)) { imgs.Add(Pixels(b)); ws.Add(b.Width); hs.Add(b.Height); PW += b.Width + 16; PH = Math.Max(PH, b.Height); }
    }
    PH += 32;
    var pv = new int[PW * PH];
    for (int i = 0; i < pv.Length; i++) pv[i] = unchecked((int)0xFF6E6E6E);
    int ground = PH - 16;
    for (int x = 0; x < PW; x++) { pv[ground * PW + x] = unchecked((int)0xFFFF3030); if (ground - guide >= 0) pv[(ground - guide) * PW + x] = unchecked((int)0xFF30FF30); }
    int ox = 16;
    for (int k = 0; k < imgs.Count; k++) { Blend(pv, PW, imgs[k], ws[k], hs[k], ox, ground - hs[k]); ox += ws[k] + 16; }
    using (var b = ToBitmap(pv, PW, PH)) b.Save(outPath, ImageFormat.Png);
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing

$dirFrames = Join-Path $dirPersonagem "frames"
$dirPreview = Join-Path $dirFrames "_preview"
New-Item -ItemType Directory -Force $dirPreview | Out-Null

# escalas por animacao (arquivo editavel: animacao=fator)
$escalas = @{}
$arqEscala = Join-Path $dirFrames "escala.txt"
if (Test-Path $arqEscala) {
  Get-Content $arqEscala | Where-Object { $_ -match '^\s*([\w-]+)\s*=\s*([\d.]+)' } | ForEach-Object {
    $escalas[$Matches[1]] = [double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture)
  }
}
# opcao no escala.txt: "_sombra=1" remove a sombra do chao (sheets com sombra cinza embaixo do boneco)
[LegadoSlicer]::Sombra = $escalas.ContainsKey('_sombra') -and $escalas['_sombra'] -gt 0
# "_tolerancia=30": fundo mais parecido com a pele (cinza claro) pede tolerancia menor
if ($escalas.ContainsKey('_tolerancia')) { $Tolerancia = [int]$escalas['_tolerancia'] }
# "n-parado=4": a sheet do parado tem 4 quadros (separa bonecos que encostam um no outro)
# "espelhar-<anim>=5,6,7,8": espelha esses quadros (contando de 1) em volta da ancora (sheet que vira no meio)
$espelhos = @{}
if (Test-Path $arqEscala) { Get-Content $arqEscala | Where-Object { $_ -match '^\s*espelhar-([\w-]+)\s*=\s*([\d,\s]+)$' } | ForEach-Object { $espelhos[$Matches[1]] = @($Matches[2] -split ',' | ForEach-Object { [int]$_.Trim() }) } }
# "ordem-<anim>=lista": ordem dos quadros (lida a parte, por ter virgulas)
$ordens = @{}
# "rebarba-super=3-17": quadros (contando de 0, antes da troca de ordem) onde tira pontinhos claros soltos
$rebarbas = @{}
if (Test-Path $arqEscala) { Get-Content $arqEscala | Where-Object { $_ -match '^\s*rebarba-([\w-]+)\s*=\s*(\d+)-(\d+)\s*$' } | ForEach-Object { $rebarbas[$Matches[1]] = @([int]$Matches[2]..[int]$Matches[3]) } }
if (Test-Path $arqEscala) { Get-Content $arqEscala | Where-Object { $_ -match '^\s*ordem-([\w-]+)\s*=\s*([\d,\s]+)$' } | ForEach-Object { $ordens[$Matches[1]] = @($Matches[2] -split ',' | ForEach-Object { [int]$_.Trim() }) } }

$meta = [ordered]@{}
# com -So: as animações que não são refeitas ficam com as medidas de antes
$metaAntes = $null
if ($So.Count -and (Test-Path (Join-Path $dirFrames "$Personagem.json"))) { $metaAntes = Get-Content (Join-Path $dirFrames "$Personagem.json") -Raw -Encoding UTF8 | ConvertFrom-Json }
$primeiros = @()
Get-ChildItem $dirFrames -Directory | Where-Object { $_.Name -ne "_preview" } | ForEach-Object {
  $anim = $_.Name
  if ($So.Count -and $So -notcontains $anim) {
    if ($metaAntes -and $metaAntes.$anim) { $meta[$anim] = $metaAntes.$anim; $primeiros += "$dirFrames\$anim\$Personagem`_$anim`_01.png" }
    return
  }
  $sheet = Get-ChildItem $_.FullName -File | Where-Object { $_.BaseName -eq "_sheet" } | Select-Object -First 1
  if (-not $sheet) { return }
  Get-ChildItem $_.FullName -Filter "$Personagem`_$anim`_*.png" | Remove-Item -Confirm:$false
  # .webp velho (ferramentas/converter-webp.html) sai junto: o jogo usa o .png ate converter de novo
  Get-ChildItem $_.FullName -Filter "$Personagem`_$anim`_*.webp" | Remove-Item -Confirm:$false
  $esc = 1.0; if ($escalas.ContainsKey($anim)) { $esc = $escalas[$anim] }
  $prefix = Join-Path $_.FullName "$Personagem`_$anim"
  [LegadoSlicer]::Esperado = 0; if ($escalas.ContainsKey("n-$anim")) { [LegadoSlicer]::Esperado = [int]$escalas["n-$anim"] }
  [LegadoSlicer]::BuracoTol = 15; if ($escalas.ContainsKey('_buracotol')) { [LegadoSlicer]::BuracoTol = [int]$escalas['_buracotol'] }
  [LegadoSlicer]::BuracoCabelo = -not $escalas.ContainsKey("semcabelo-$anim")
  [LegadoSlicer]::CabeloDens = 25; if ($escalas.ContainsKey('_cabelodens')) { [LegadoSlicer]::CabeloDens = [int]$escalas['_cabelodens'] }
  if ($escalas.ContainsKey("cabelodens-$anim")) { [LegadoSlicer]::CabeloDens = [int]$escalas["cabelodens-$anim"] }
  [LegadoSlicer]::CabeloTol = 0; if ($escalas.ContainsKey('_cabelotol')) { [LegadoSlicer]::CabeloTol = [int]$escalas['_cabelotol'] }
  if ($escalas.ContainsKey("cabelotol-$anim")) { [LegadoSlicer]::CabeloTol = [int]$escalas["cabelotol-$anim"] }
  [LegadoSlicer]::CabeloTodo = $escalas.ContainsKey("cabelotodo-$anim") -and $escalas["cabelotodo-$anim"] -gt 0
  [LegadoSlicer]::CabeloBorda = 0; if ($escalas.ContainsKey('_cabeloborda')) { [LegadoSlicer]::CabeloBorda = [int]$escalas['_cabeloborda'] }
  if ($escalas.ContainsKey("cabeloborda-$anim")) { [LegadoSlicer]::CabeloBorda = [int]$escalas["cabeloborda-$anim"] }
  [LegadoSlicer]::Furos = $escalas.ContainsKey('_furos') -and $escalas['_furos'] -gt 0 -and -not ($escalas.ContainsKey("furos-$anim") -and $escalas["furos-$anim"] -eq 0)
  if ($escalas.ContainsKey("furos-$anim") -and $escalas["furos-$anim"] -gt 0) { [LegadoSlicer]::Furos = $true }
  [LegadoSlicer]::FurosVao = 600; if ($escalas.ContainsKey('_furosvao')) { [LegadoSlicer]::FurosVao = [int]$escalas['_furosvao'] }
  if ($escalas.ContainsKey("furosvao-$anim")) { [LegadoSlicer]::FurosVao = [int]$escalas["furosvao-$anim"] }
  [LegadoSlicer]::FurosPreto = 6; if ($escalas.ContainsKey('_furospreto')) { [LegadoSlicer]::FurosPreto = [int]$escalas['_furospreto'] }
  [LegadoSlicer]::FurosFechar = 3; if ($escalas.ContainsKey('_furosfechar')) { [LegadoSlicer]::FurosFechar = [int]$escalas['_furosfechar'] }
  if ($escalas.ContainsKey("furosfechar-$anim")) { [LegadoSlicer]::FurosFechar = [int]$escalas["furosfechar-$anim"] }
  [LegadoSlicer]::Juntar = ($escalas.ContainsKey('_juntar') -and $escalas['_juntar'] -gt 0 -and -not ($escalas.ContainsKey("juntar-$anim") -and $escalas["juntar-$anim"] -eq 0)) -or ($escalas.ContainsKey("juntar-$anim") -and $escalas["juntar-$anim"] -gt 0)
  [LegadoSlicer]::JuntarPerto = 0; if ($escalas.ContainsKey("juntarperto-$anim")) { [LegadoSlicer]::JuntarPerto = [int]$escalas["juntarperto-$anim"] }
  [LegadoSlicer]::JuntarFracao = 0.5; if ($escalas.ContainsKey('_juntarfracao')) { [LegadoSlicer]::JuntarFracao = $escalas['_juntarfracao'] }
  if ($escalas.ContainsKey("juntarfracao-$anim")) { [LegadoSlicer]::JuntarFracao = $escalas["juntarfracao-$anim"] }
  [LegadoSlicer]::Fechar = 0; if ($escalas.ContainsKey('_fechar')) { [LegadoSlicer]::Fechar = [int]$escalas['_fechar'] }
  if ($escalas.ContainsKey("fechar-$anim")) { [LegadoSlicer]::Fechar = [int]$escalas["fechar-$anim"] }
  [LegadoSlicer]::Grade = $escalas.ContainsKey("grade-$anim") -and $escalas["grade-$anim"] -gt 0
  # "_preto=0": sheets de fundo preto vao pelo corte normal; "preto-especial=1" volta pro modo de efeitos
  [LegadoSlicer]::SemModoPreto = $escalas.ContainsKey('_preto') -and $escalas['_preto'] -eq 0 -and -not ($escalas.ContainsKey("preto-$anim") -and $escalas["preto-$anim"] -gt 0)
  # "linha-pular=1": quadros numa linha so (os do ar ficam mais alto, mas a ordem e da esquerda pra direita)
  [LegadoSlicer]::Linha = $escalas.ContainsKey("linha-$anim") -and $escalas["linha-$anim"] -gt 0
  # "nevoa-super-saida=1": fumaca clara vira semi-transparente
  [LegadoSlicer]::Nevoa = $escalas.ContainsKey("nevoa-$anim") -and $escalas["nevoa-$anim"] -gt 0
  # "rebarba-super=1": tira pontinhos claros soltos na borda
  [LegadoSlicer]::Rebarba = $null
  if ($rebarbas.ContainsKey($anim)) { $hs = New-Object "System.Collections.Generic.HashSet[int]"; foreach ($q in $rebarbas[$anim]) { [void]$hs.Add($q) }; [LegadoSlicer]::Rebarba = $hs }
  # "soltos-soco-forte=0": nao gruda pedacinhos soltos no boneco (riscos de movimento)
  [LegadoSlicer]::SemSoltos = $escalas.ContainsKey("soltos-$anim") -and $escalas["soltos-$anim"] -eq 0
  # "tronco-chute-forte-ar=1": ancora no tronco em vez do pe
  [LegadoSlicer]::Tronco = $escalas.ContainsKey("tronco-$anim") -and $escalas["tronco-$anim"] -gt 0
  # "clarao-super=4": tira 4 camadas de borda bem clara (aura no fundo branco)
  [LegadoSlicer]::Clarao = 0; if ($escalas.ContainsKey("clarao-$anim")) { [LegadoSlicer]::Clarao = [int]$escalas["clarao-$anim"] }
  # "_borda=3" (ou "borda-especial=0"): PNG transparente com contorno branco -> tira ate 3 camadas
  [LegadoSlicer]::BordaClara = 0; if ($escalas.ContainsKey('_borda')) { [LegadoSlicer]::BordaClara = [int]$escalas['_borda'] }
  if ($escalas.ContainsKey("borda-$anim")) { [LegadoSlicer]::BordaClara = [int]$escalas["borda-$anim"] }
  [LegadoSlicer]::FundoBranco = -not ($escalas.ContainsKey("fundo-$anim") -and $escalas["fundo-$anim"] -eq 0)
  # "_buraco=200": buraco fechado branco menor que isso volta pro boneco (estampa, colar)
  [LegadoSlicer]::BuracoMin = 30; if ($escalas.ContainsKey('_buraco')) { [LegadoSlicer]::BuracoMin = [int]$escalas['_buraco'] }
  # "_limpar=1": limpa contorno branco e buraquinhos no cabelo (fundo branco); "limpar-super=0" desliga numa animacao
  [LegadoSlicer]::Limpar = $escalas.ContainsKey('_limpar') -and $escalas['_limpar'] -gt 0 -and -not ($escalas.ContainsKey("limpar-$anim") -and $escalas["limpar-$anim"] -eq 0)
  # "quadril-parado=1" (ou "_quadril=1" pra todas as que nao tem tronco): ancora no meio do corpo
  [LegadoSlicer]::Quadril = ($escalas.ContainsKey("quadril-$anim") -and $escalas["quadril-$anim"] -gt 0) -or
                            ($escalas.ContainsKey('_quadril') -and $escalas['_quadril'] -gt 0 -and -not ($escalas.ContainsKey("quadril-$anim") -and $escalas["quadril-$anim"] -eq 0))
  # "tol-super=16": tolerancia propria (brilho claro da aura perto do cinza do fundo)
  $tolAnim = $Tolerancia; if ($escalas.ContainsKey("tol-$anim")) { $tolAnim = [int]$escalas["tol-$anim"] }
  $log = [LegadoSlicer]::Process($sheet.FullName, $prefix, (Join-Path $dirPreview "$anim.png"), $tolAnim, $esc)
  "{0,-14} {1}" -f $anim, $log
  # "tirar-especial=14": descarta o quadro 14 da sheet (contando a partir de 1) e renumera os seguintes
  $nFrames = [LegadoSlicer]::LastN
  if ($escalas.ContainsKey("tirar-$anim")) {
    $tirar = [int]$escalas["tirar-$anim"]
    if ($tirar -ge 1 -and $tirar -le $nFrames) {
      Remove-Item ("{0}_{1:D2}.png" -f $prefix, $tirar) -Confirm:$false
      for ($k = $tirar + 1; $k -le $nFrames; $k++) {
        Rename-Item ("{0}_{1:D2}.png" -f $prefix, $k) ("{0}_{1:D2}.png" -f (Split-Path $prefix -Leaf), ($k - 1))
      }
      $nFrames--
      "{0,-14} quadro {1} retirado (tirar-{0}) -> {2} frames" -f $anim, $tirar, $nFrames
    }
  }
  # "ordem-super-saida=0,1,2,3,6,4,5,7,8,9,10": troca a ordem dos quadros (contando de 0)
  if ($ordens.ContainsKey($anim)) {
    $ord = $ordens[$anim]
    if ($ord.Count -eq $nFrames) {
      $dirA = Split-Path $prefix -Parent; $leaf = Split-Path $prefix -Leaf
      for ($k = 0; $k -lt $nFrames; $k++) { Rename-Item ("{0}_{1:D2}.png" -f $prefix, ($k + 1)) ("tmp_{0:D2}.png" -f ($k + 1)) }
      for ($k = 0; $k -lt $nFrames; $k++) { Rename-Item (Join-Path $dirA ("tmp_{0:D2}.png" -f ($ord[$k] + 1))) ("{0}_{1:D2}.png" -f $leaf, ($k + 1)) }
      "{0,-14} nova ordem: {1}" -f $anim, ($ord -join ",")
    } else { "{0,-14} ordem ignorada: {1} quadros na lista, {2} na sheet" -f $anim, $ord.Count, $nFrames }
  }
  if ($espelhos.ContainsKey($anim)) {
    $ax = [LegadoSlicer]::LastAX
    foreach ($q in $espelhos[$anim]) {
      $arqQ = "{0}_{1:D2}.png" -f $prefix, $q
      if (-not (Test-Path $arqQ)) { continue }
      $src = [Drawing.Bitmap]::FromFile($arqQ)
      $bmp = New-Object Drawing.Bitmap $src.Width, $src.Height, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
      $gr = [Drawing.Graphics]::FromImage($bmp); $gr.InterpolationMode = 'NearestNeighbor'; $gr.PixelOffsetMode = 'Half'
      # espelha pela largura inteira (em volta da âncora cortava o que passava da borda); a posição se acerta no jogo (desloca)
      $gr.TranslateTransform($src.Width, 0); $gr.ScaleTransform(-1, 1); $gr.DrawImage($src, 0, 0, $src.Width, $src.Height)
      $gr.Dispose(); $src.Dispose(); $bmp.Save($arqQ, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    }
    "{0,-14} espelhados: {1}" -f $anim, ($espelhos[$anim] -join ',')
  }
  $meta[$anim] = [ordered]@{
    frames = $nFrames; largura = [LegadoSlicer]::LastW; altura = [LegadoSlicer]::LastH
    ancoraX = [LegadoSlicer]::LastAX; ancoraY = [LegadoSlicer]::LastAY
  }
  $primeiros += "$prefix`_01.png"
}

$json = $meta | ConvertTo-Json -Depth 3
$json | Set-Content (Join-Path $dirFrames "$Personagem.json") -Encoding UTF8
# versao .js do mesmo dado: o jogo carrega mesmo abrindo o HTML direto (sem servidor)
"window.LEGADO_SPRITES = window.LEGADO_SPRITES || {};`r`nwindow.LEGADO_SPRITES['$Personagem'] = $json;" |
  Set-Content (Join-Path $dirFrames "$Personagem.js") -Encoding UTF8
if ($primeiros.Count -gt 0) { [LegadoSlicer]::Lineup([string[]]$primeiros, (Join-Path $dirPreview "_lineup.png"), 400) }

