# Natsu

Tipo: Jogável · **Lote 1 (v1)**

## Na cena
- O que faz: artista — rap
- Estilo / marca registrada: rimas pesadas, flow bruto
- Bairro / quebrada: _(a definir)_

## Visual LGD
- Camisa LEGADO preta
- Bermuda jeans clara
- Bota Timberland
- Cores principais: preto, azul-claro (jeans), caramelo (bota)

## Habilidades
- Especial (meia barra): _(em desenvolvimento — por enquanto usa soco forte + bola de energia roxa)_
- Super (barra cheia): **Purple Dragon** — carrega aura roxa, invoca um dragão e solta um raio (acerta 3x)

## Checklist de arte — movimentos básicos (foco agora)
`[s]` = sheet original em `_sheet.jpg` · `[x]` = recortado em PNG transparente

| Animação      | Frames | Status |
|---------------|--------|--------|
| parado        | 4 | [x] |
| andar-frente  | 6 | [x] |
| andar-tras    | 6 | [x] |
| pular         | 6 | [x] ⚠ desenhado de frente — refazer de lado |
| agachar       | 3 | [x] |
| soco-fraco    | 3 | [x] |
| soco-forte    | 4 | [x] |
| chute-fraco   | 3 | [x] |
| chute-forte   | 4 | [x] |
| defesa        | 2 | [x] |
| dano          | 3 | [x] |
| queda         | 4 | [x] |
| levantar      | 4 | [x] |
| ko            | 1 | [ ] falta gerar |
| vitoria       | 4 | [x] (de frente — ok para vitória) |
| derrota       | 2 | [x] |

Recorte: `ferramentas/recortar-sprites.ps1 -Personagem natsu`
- Escala por animação em `frames/escala.txt` (meta: ~400 px de altura na posição de luta)
- Conferir em `frames/_preview/` (`_lineup.png` compara o tamanho de todas)
- Tamanho e âncora (pé) de cada animação em `frames/natsu.json`

## Depois
- [ ] Fotos de referência em `_referencias/`
- [ ] Retrato da tela de seleção em `retrato/`
- [ ] especial - [x] super (Purple Dragon, 11 frames, fundo preto)

> Sprites já existem — falta organizar nas pastas de `frames/`.
