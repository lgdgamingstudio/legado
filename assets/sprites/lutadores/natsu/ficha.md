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
- Especial (meia barra): aura roxa, chama o dragão, avança e solta uma sequência de golpes que termina numa explosão (15 frames, MIDBAR)
- Super (barra cheia): **Purple Dragon** — aura, dragão, bola de fogo que explode no oponente, garras do dragão e soco no chão (24 frames, FULLBAR)

## Checklist de arte — movimentos básicos (foco agora)
`[s]` = sheet original em `_sheet.jpg` · `[x]` = recortado em PNG transparente

| Animação       | Frames | Status |
|----------------|--------|--------|
| parado         | 4 | [x] |
| andar-frente   | 7 | [x] |
| andar-tras     | 6 | [x] |
| pular          | 8 | [x] |
| mortal-frente  | 9 | [x] |
| mortal-tras    | 7 | [x] |
| agachar        | 4 | [x] (segura no 3º frame) |
| defesa         | 5 | [x] (segura no 4º frame) |
| soco-fraco     | 4 | [x] |
| soco-forte     | 5 | [x] |
| chute-fraco    | 3 | [x] |
| chute-forte    | 4 | [x] |
| uppercut       | 6 | [x] (agachado + soco forte) |
| rasteira       | 5 | [x] (agachado + chute forte) |
| soco-fraco-ar  | 5 | [x] |
| soco-forte-ar  | 6 | [x] |
| chute-fraco-ar | 5 | [x] |
| chute-forte-ar | 5 | [x] |
| dano           | 3 | [x] |
| queda          | 4 | [x] ⚠ último frame (deitado) veio menor na sheet |
| levantar       | 4 | [x] |
| ko             | — | [ ] falta gerar (usa a queda) |
| vitoria        | 4 | [x] |
| derrota        | 2 | [x] |
| especial       | 15 | [x] MIDBAR |
| super          | 24 | [x] FULLBAR |

Set novo (fundo roxo), de `Natsu.rar` — dez/2026.

Recorte: `ferramentas/recortar-sprites.ps1 -Personagem natsu`
- Escala por animação em `frames/escala.txt` (meta: ~400 px de altura na posição de luta)
- Conferir em `frames/_preview/` (`_lineup.png` compara o tamanho de todas)
- Tamanho e âncora (pé) de cada animação em `frames/natsu.json`

## Depois
- [ ] Fotos de referência em `_referencias/`
- [ ] Retrato da tela de seleção em `retrato/`

> Sprites já existem — falta organizar nas pastas de `frames/`.
