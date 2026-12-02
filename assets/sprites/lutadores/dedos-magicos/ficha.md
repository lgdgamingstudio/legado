# Dedos Mágicos

Tipo: Jogável

## Na cena
- O que faz (rap, produção, DJ, grafite, etc.): _(a definir)_
- Estilo / marca registrada (gíria, gesto, visual): _(a definir)_
- Bairro / quebrada: _(a definir)_

## Visual
- Camiseta azul "Legado" com buldogue, calça preta larga, tênis pretos, braço tatuado, dreadlocks

## Habilidades
- Golpe especial (meia barra): arrancada estilo corrida de anime (braços pra trás) com fogo azul nos pés —
  3 investidas em cima do oponente, recuando entre elas, a última com explosão azul; depois volta correndo
  pro lugar e fica em guarda. Partes `especial` → `especial-2` → `especial-3`
- Super (barra cheia): **Punhos Mágicos** — vira loiro com olhos azuis brilhando e aura azul (`super`), forma
  os punhos de energia nas mãos (`super-2`), controla dois punhos gigantes que voam e socam o oponente: um,
  o outro e os dois juntos numa explosão gigante (`super-3`, punhos desenhados no jogo com as imagens de
  `efeitos/`) e volta à aparência normal (`super-saida`)
- Sem sheet própria: `dano` (3 primeiros quadros do K.O.)
- Fora do jogo por enquanto: `transformação.png` (pose única grande da transformação)

## Sprites
- Sheets originais em `_referencias/sheets-originais/`. Quase todas já vêm em PNG transparente: o recorte usa
  o próprio alfa (sem tirar fundo). `SUPER PARTE 4.jpg` (fundo branco) é a `super-saida`
- GETUP tinha uma linha branca embaixo e a super parte 3 tinha grade: as `_sheet.png` de `levantar` e
  `super-3` já estão sem elas
- Efeitos do super (`efeitos/punho.png`, `punhos.png`, `impacto.png`, `explosao-final.png`): receitas
  `_referencias/receitas/efeito-*.json` (rodar `ferramentas\preparar-sheet.ps1`)
- Os PNGs vieram com contorno branco fino: `_borda=3` no escala.txt tira até 3 camadas de borda clara
- Andar: o 1º quadro de cada sheet é a guarda larga do parado (tirado). No jogo, `desloca` põe o tronco de
  cada quadro do andar no mesmo lugar do parado (medido pela camiseta)
- Régua: parado quadro 1 com ~400 px; as outras sheets pela altura da guarda + tamanho da camiseta azul

## Checklist de arte
- [x] parado  - [x] andar  - [x] pular  - [x] agachar
- [x] soco    - [x] chute  - [x] defesa
- [x] especial - [x] super
- [ ] dano (sheet própria) - [x] vitoria - [x] derrota - [x] queda/ko - [x] levantar
- [ ] Retrato da tela de seleção em `retrato/`
