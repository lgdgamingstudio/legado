// LEGADO - "fast start" de .m4a/.mp4: move o índice (moov) pro começo do arquivo.
// O conversor do Windows grava o moov no fim; aí o navegador precisa baixar o arquivo inteiro
// antes de tocar. Com o moov no começo a música começa a tocar enquanto o resto baixa.
// Uso: node ferramentas/m4a-inicio-rapido.js arquivo.m4a [outro.m4a ...]
const fs = require('fs');

function caixas(b, ini, fim) {
  const lista = [];
  let p = ini;
  while (p + 8 <= fim) {
    let tam = b.readUInt32BE(p), cab = 8;
    const tipo = b.toString('latin1', p + 4, p + 8);
    if (tam === 1) { tam = Number(b.readBigUInt64BE(p + 8)); cab = 16; }
    else if (tam === 0) tam = fim - p;
    if (tam < cab) break;
    lista.push({ tipo, ini: p, tam, cab });
    p += tam;
  }
  return lista;
}
const CONTEINERES = new Set(['moov', 'trak', 'mdia', 'minf', 'stbl', 'edts', 'dinf', 'mvex', 'udta']);
// soma "desvio" em todas as posições de pedaço (stco = 32 bits, co64 = 64 bits) dentro do moov
function corrigir(b, ini, fim, desvio) {
  for (const c of caixas(b, ini, fim)) {
    const corpo = c.ini + c.cab;
    if (CONTEINERES.has(c.tipo)) corrigir(b, corpo, c.ini + c.tam, desvio);
    else if (c.tipo === 'stco') {
      const n = b.readUInt32BE(corpo + 4);
      for (let i = 0; i < n; i++) { const q = corpo + 8 + i * 4; b.writeUInt32BE(b.readUInt32BE(q) + desvio, q); }
    } else if (c.tipo === 'co64') {
      const n = b.readUInt32BE(corpo + 4);
      for (let i = 0; i < n; i++) { const q = corpo + 8 + i * 8; b.writeBigUInt64BE(b.readBigUInt64BE(q) + BigInt(desvio), q); }
    }
  }
}
for (const arq of process.argv.slice(2)) {
  const b = fs.readFileSync(arq);
  const topo = caixas(b, 0, b.length);
  const iMoov = topo.findIndex(c => c.tipo === 'moov'), iMdat = topo.findIndex(c => c.tipo === 'mdat');
  if (iMoov < 0 || iMdat < 0) { console.log(arq, ': sem moov/mdat, não mexi'); continue; }
  if (iMoov < iMdat) { console.log(arq, ': já está com início rápido'); continue; }
  const moov = Buffer.from(b.subarray(topo[iMoov].ini, topo[iMoov].ini + topo[iMoov].tam));
  // o moov vai pra antes do mdat: tudo que estava no mdat anda "tamanho do moov" pra frente
  corrigir(moov, 8, moov.length, moov.length);
  const partes = [];
  topo.forEach((c, i) => {
    if (i === iMoov) return;
    if (i === iMdat) partes.push(moov);
    partes.push(b.subarray(c.ini, c.ini + c.tam));
  });
  fs.writeFileSync(arq, Buffer.concat(partes));
  console.log(arq, ': moov movido pro começo (' + caixas(fs.readFileSync(arq), 0, fs.statSync(arq).size).map(c => c.tipo).join(' ') + ')');
}
