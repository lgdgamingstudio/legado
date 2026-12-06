// LEGADO - corta o silêncio do começo de um .wav (PCM 16 bits).
// Acha a primeira amostra acima do limite e corta tudo antes dela (deixa uns milissegundos de folga).
// Uso: node ferramentas/wav-cortar-silencio.js entrada.wav saida.wav [limite=200] [folgaMs=10]
const fs = require('fs');
const [entrada, saida, lim = '200', folga = '10'] = process.argv.slice(2);
const b = fs.readFileSync(entrada);
if (b.toString('latin1', 0, 4) !== 'RIFF' || b.toString('latin1', 8, 12) !== 'WAVE') throw new Error('não é WAV');
// acha os pedaços fmt e data
let p = 12, fmt = null, dados = null;
while (p + 8 <= b.length) {
  const id = b.toString('latin1', p, p + 4), tam = b.readUInt32LE(p + 4);
  if (id === 'fmt ') fmt = { ini: p + 8, tam };
  if (id === 'data') { dados = { ini: p + 8, tam: Math.min(tam, b.length - p - 8) }; break; }
  p += 8 + tam + (tam % 2);
}
const canais = b.readUInt16LE(fmt.ini + 2), taxa = b.readUInt32LE(fmt.ini + 4), bits = b.readUInt16LE(fmt.ini + 14);
if (bits !== 16) throw new Error('só PCM 16 bits (este é ' + bits + ')');
const quadro = canais * 2, nQuadros = Math.floor(dados.tam / quadro);
let primeiro = 0;
achar: for (let i = 0; i < nQuadros; i++)
  for (let c = 0; c < canais; c++)
    if (Math.abs(b.readInt16LE(dados.ini + i * quadro + c * 2)) > +lim) { primeiro = i; break achar; }
const corte = Math.max(0, primeiro - Math.round(taxa * +folga / 1000));
const novos = b.subarray(dados.ini + corte * quadro, dados.ini + nQuadros * quadro);
// cabeçalho novo: RIFF + fmt original + data com o tamanho novo
const fmtBuf = b.subarray(fmt.ini - 8, fmt.ini + fmt.tam + (fmt.tam % 2));
const cab = Buffer.alloc(12); cab.write('RIFF', 0, 'latin1'); cab.write('WAVE', 8, 'latin1');
const dcab = Buffer.alloc(8); dcab.write('data', 0, 'latin1'); dcab.writeUInt32LE(novos.length, 4);
cab.writeUInt32LE(4 + fmtBuf.length + 8 + novos.length, 4);
fs.writeFileSync(saida, Buffer.concat([cab, fmtBuf, dcab, novos]));
console.log(`${entrada}: silêncio no começo = ${(primeiro / taxa).toFixed(3)} s, cortei ${(corte / taxa).toFixed(3)} s ` +
            `(${canais} canais, ${taxa} Hz) → ${saida}`);
