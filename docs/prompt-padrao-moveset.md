# LEGADO — Prompt padrão do move set completo

Serve para **todos os personagens**. Cada sprite sheet sai de um prompt montado com 3 blocos:

```
[BLOCO A — PERSONAGEM]  +  [BLOCO DA ANIMAÇÃO]  +  [BLOCO B — REGRAS TÉCNICAS]
```

- **Bloco A**: nunca muda. Cola sempre no começo. **Não precisa preencher nada**: o personagem vem da imagem de referência anexada.
- **Bloco da animação**: muda a cada sprite (lista mais abaixo).
- **Bloco B**: nunca muda. Cola sempre no final.

Sempre anexe a **mesma imagem de referência** (a do Passo 0) em todos os prompts do personagem. Ela é a única fonte da aparência dele.

---

## Passo 0 — Referência travada (fazer antes de tudo)

O que mais estragou os sprites até agora foi a roupa e o corpo mudando de uma sheet pra outra. Então, antes das animações, gere **uma** imagem de referência de lado e use só ela daí pra frente. Anexe a foto/arte original do personagem e use:

```
Crie uma folha de referência (model sheet) de um personagem de jogo de luta 2D em pixel art 16-bit, estilo arcade clássico dos anos 90.

[COLE O BLOCO A]

Mostre o personagem de corpo inteiro, em pé, em posição de luta, em VISÃO LATERAL PURA (perfil), olhando para a DIREITA. Apenas 1 personagem, centralizado, ocupando cerca de 80% da altura da imagem.

[COLE O BLOCO B]
```

Gere até ficar perfeita: roupa certa, cores certas, proporção certa. **Essa imagem vira a referência de todas as animações.** Salve em `_referencias/referencia-lateral.png`.

---

## BLOCO A — Personagem (colar sempre, sem mudar)

```
PERSONAGEM: siga SEMPRE e EXATAMENTE as características da imagem de referência anexada. Ela é a referência visual absoluta do personagem.
O personagem deve ser IDÊNTICO à referência em todos os frames:
- mesmo rosto, mesmo cabelo, mesma barba, mesmo tom de pele;
- mesma roupa, mesmas cores, mesmas estampas e logos, no mesmo lugar;
- mesmo calçado;
- mesmos acessórios (óculos, correntes, relógio, boné etc.);
- mesmas tatuagens e marcas;
- mesma altura, mesmo porte e mesma proporção corporal.
Não adicionar, remover ou trocar nenhuma peça de roupa, acessório ou detalhe. Não inventar nada que não esteja na referência.
```

---

## BLOCO B — Regras técnicas (colar sempre, sem mudar)

```
REGRAS TÉCNICAS DA SPRITE SHEET (obrigatórias):
- Pixel art 16-bit real, pixels nítidos, estilo arcade clássico de jogo de luta dos anos 90. Sem anti-aliasing borrado, sem estilo 3D, sem pintura realista.
- VISÃO LATERAL PURA (perfil) em todos os frames. Personagem olhando para a DIREITA. Nunca de frente, nunca de costas, nunca 3/4.
- FUNDO: uma única cor sólida e chapada, verde-limão puro (#00FF00), igual em toda a imagem. Sem degradê, sem textura, sem vinheta, sem cenário.
- SEM SOMBRA NO CHÃO, sem linha de chão, sem reflexo.
- SEM TEXTO: nenhum número, legenda, título, seta ou marca d'água.
- Frames em UMA LINHA horizontal, da esquerda para a direita, na ordem da animação.
- ESPAÇO VAZIO entre os frames: nenhum frame pode encostar no outro (nem braço, nem perna, nem efeito). Deixe um vão de fundo limpo entre cada boneco.
- Mesma escala em todos os frames: o personagem tem exatamente a mesma altura e o mesmo tamanho de cabeça, mãos e pés em todos os frames.
- Os pés de todos os frames apoiados na MESMA linha de base (exceto quando a animação diz que o personagem está no ar).
- Corpo inteiro visível em todos os frames, nada cortado pela borda da imagem.
- Exatamente o número de frames pedido. Nem mais, nem menos.
- Imagem final em formato paisagem (horizontal), alta resolução.
```

> **Se o personagem usar roupa verde**, troque o fundo por magenta puro (#FF00FF) nesse personagem. O recortador lê a cor do fundo sozinho, só precisa ser chapada.

---

## Blocos das animações

Cada bloco abaixo diz **a pasta** onde a sheet vai (`frames/<pasta>/_sheet.png`) e **quantos frames** tem. Os números de frames batem com o motor do jogo, então não mude sem avisar.

### Movimento

#### `parado` — IDLE (4 frames, em loop)
```
ANIMAÇÃO: IDLE (parado em guarda, respirando) — 4 frames em loop.
1. Posição de luta neutra, guarda alta, pernas afastadas.
2. Corpo sobe levemente na respiração.
3. Pequeno movimento de tronco e ombros.
4. Volta quase à posição 1 (para o loop emendar).
Pés fixos no mesmo lugar em todos os frames. Movimento sutil.
```

#### `andar-frente` — WALK FORWARD (6 frames, em loop)
```
ANIMAÇÃO: WALK FORWARD (andando em direção ao adversário, para a direita) — 6 frames em loop.
1. Posição de luta.
2. Perna da frente começa a avançar.
3. Peso passa para a perna da frente.
4. Perna de trás avança.
5. Corpo estabiliza.
6. Pose de transição que emenda no frame 1.
Mantém a guarda durante toda a caminhada. Não virar de costas.
```

#### `andar-tras` — WALK BACKWARD (6 frames, em loop)
```
ANIMAÇÃO: WALK BACKWARD (recuando, afastando-se do adversário, ainda olhando para a direita) — 6 frames em loop.
1. Posição de luta.
2. Tronco inclina levemente para trás.
3. Pé de trás recua.
4. Peso passa para trás.
5. Pé da frente acompanha.
6. Pose de transição que emenda no frame 1.
Recuo cauteloso, com guarda. Continua olhando para a direita.
```

#### `pular` — JUMP (6 frames)
```
ANIMAÇÃO: JUMP (salto vertical) — 6 frames.
1. Preparação: joelhos flexionados, ainda no chão.
2. Impulso: corpo esticando, saindo do chão.
3. Subindo no ar, pernas começando a dobrar.
4. Ápice do salto, pernas dobradas (joelhos para cima).
5. Descendo, pernas se esticando para o pouso.
6. Aterrissagem, joelhos flexionados, voltando à guarda.
Salto vertical, sem andar para os lados. Visão lateral (nunca de frente).
```

#### `mortal-frente` — FORWARD FLIP (6 frames)  ⭐ novo
```
ANIMAÇÃO: FORWARD FLIP (salto mortal para a frente, na direção do adversário) — 6 frames.
1. Preparação: agachado, pronto para saltar.
2. Impulso para cima e para a frente, braços subindo.
3. No ar, corpo encolhido (grupado), começando a girar para a frente.
4. De cabeça para baixo, totalmente grupado, no meio do giro.
5. Terminando o giro, pernas se abrindo para baixo.
6. Aterrissagem em pé, joelhos flexionados, em guarda.
O giro é para a frente (sentido horário visto de lado). Personagem continua olhando para a direita no início e no fim.
```

#### `mortal-tras` — BACK FLIP (6 frames)  ⭐ novo
```
ANIMAÇÃO: BACK FLIP (salto mortal para trás, afastando-se do adversário) — 6 frames.
1. Preparação: agachado, peso para trás.
2. Impulso para cima e para trás, braços subindo, peito para cima.
3. No ar, corpo arqueado para trás, começando a girar.
4. De cabeça para baixo, grupado, no meio do giro.
5. Terminando o giro, pernas voltando para baixo.
6. Aterrissagem em pé, joelhos flexionados, em guarda.
O giro é para trás (sentido anti-horário visto de lado). Personagem continua olhando para a direita no início e no fim.
```

#### `agachar` — CROUCH (3 frames)
```
ANIMAÇÃO: CROUCH (agachar) — 3 frames.
1. Posição de luta em pé.
2. Joelhos dobrando, tronco descendo, guarda mantida.
3. Totalmente agachado em posição defensiva (sem sentar no chão).
```

#### `defesa` — BLOCK (2 frames)
```
ANIMAÇÃO: BLOCK (defesa em pé) — 2 frames.
1. Entrando na defesa: tronco recua um pouco, braços sobem.
2. Defesa firme: antebraços protegendo rosto e tronco, joelhos levemente flexionados.
Sem escudo, sem brilho, sem efeito.
```

### Golpes no chão

#### `soco-fraco` — LIGHT PUNCH (3 frames)
```
ANIMAÇÃO: LIGHT PUNCH (soco rápido) — 3 frames.
1. Posição de luta.
2. Jab rápido: braço da frente totalmente esticado para a direita na altura do rosto.
3. Braço voltando para a guarda.
Golpe curto, sem deslocar o corpo. Sem efeito de impacto.
```

#### `soco-forte` — HEAVY PUNCH (4 frames)
```
ANIMAÇÃO: HEAVY PUNCH (soco forte) — 4 frames.
1. Preparação: braço de trás recuado, tronco girando para trás.
2. Peso indo para a frente, soco saindo.
3. Soco totalmente esticado para a direita, tronco girado, pose de impacto.
4. Recuperação, voltando para a guarda.
Mais lento e pesado que o soco fraco. Sem efeito de impacto.
```

#### `chute-fraco` — LIGHT KICK (3 frames)
```
ANIMAÇÃO: LIGHT KICK (chute rápido) — 3 frames.
1. Posição de luta.
2. Chute rápido: perna da frente esticada para a direita na altura da cintura.
3. Perna voltando para a guarda.
Equilibrado, tronco quase parado. Sem efeito de impacto.
```

#### `chute-forte` — HEAVY KICK (4 frames)
```
ANIMAÇÃO: HEAVY KICK (chute forte) — 4 frames.
1. Preparação: corpo inclina, perna recua.
2. Perna subindo e começando a esticar.
3. Chute totalmente esticado para a direita na altura da cabeça, pose de impacto.
4. Recuperação, perna voltando para a guarda.
Maior alcance e amplitude que o chute fraco. Sem efeito de impacto.
```

### Golpes no ar  ⭐ novo

Mesmos golpes do chão, mas **durante o pulo**. Em todos: personagem no ar, **nenhum pé encosta no chão**, pernas dobradas como no ápice do `pular`.

#### `soco-fraco-ar` — JUMP LIGHT PUNCH (3 frames)
```
ANIMAÇÃO: JUMP LIGHT PUNCH (soco rápido no ar) — 3 frames.
Personagem está NO AR durante um salto, pernas dobradas, nenhum pé no chão.
1. No ar, em guarda, pernas grupadas.
2. Soco rápido para a frente e levemente para baixo (diagonal), braço esticado.
3. Braço voltando para a guarda, ainda no ar.
```

#### `soco-forte-ar` — JUMP HEAVY PUNCH (4 frames)
```
ANIMAÇÃO: JUMP HEAVY PUNCH (soco forte no ar) — 4 frames.
Personagem está NO AR durante um salto, nenhum pé no chão.
1. No ar, braço recuado acima da cabeça, preparando.
2. Tronco girando, soco descendo.
3. Soco forte totalmente esticado para a frente e para baixo (diagonal), pose de impacto.
4. Recuperação no ar, voltando à guarda.
```

#### `chute-fraco-ar` — JUMP LIGHT KICK (3 frames)
```
ANIMAÇÃO: JUMP LIGHT KICK (chute rápido no ar) — 3 frames.
Personagem está NO AR durante um salto, nenhum pé no chão.
1. No ar, pernas grupadas, em guarda.
2. Uma perna esticada para a frente e levemente para baixo, a outra dobrada.
3. Perna voltando a dobrar, ainda no ar.
```

#### `chute-forte-ar` — JUMP HEAVY KICK (4 frames)
```
ANIMAÇÃO: JUMP HEAVY KICK (voadora) — 4 frames.
Personagem está NO AR durante um salto, nenhum pé no chão.
1. No ar, perna da frente recolhida junto ao peito.
2. Corpo inclinando para trás, perna começando a esticar.
3. Voadora: perna totalmente esticada para a frente e para baixo (diagonal), corpo inclinado, pose de impacto.
4. Recuperação no ar, pernas voltando a dobrar.
```

### Apanhando e fim de luta

#### `dano` — HIT REACTION (3 frames)
```
ANIMAÇÃO: HIT REACTION (levando golpe em pé) — 3 frames.
1. Posição de luta.
2. Atingido: tronco jogado para trás, cabeça virada, guarda aberta.
3. Recuperando o equilíbrio, voltando para a guarda.
Pés continuam no chão. Sem sangue, sem efeito de impacto.
```

#### `queda` — KNOCKDOWN (4 frames)
```
ANIMAÇÃO: KNOCKDOWN (derrubado por golpe forte, caindo para trás, para a ESQUERDA) — 4 frames.
1. Desequilibrado, tronco jogado para trás.
2. Pés saindo do chão, corpo caindo de costas.
3. Batendo no chão (costas e quadril).
4. Deitado de costas no chão, cabeça para a esquerda, pés para a direita.
Sem sangue.
```

#### `levantar` — GET UP (4 frames)
```
ANIMAÇÃO: GET UP (levantando do chão) — 4 frames.
1. Deitado de costas no chão (mesma pose do último frame do KNOCKDOWN).
2. Apoiando as mãos, levantando o tronco.
3. Ajoelhado num joelho, subindo.
4. De pé, em posição de luta.
```

#### `ko` — KO (1 frame)
```
ANIMAÇÃO: KO (nocauteado) — 1 frame único.
Deitado de costas no chão, desacordado, braços e pernas relaxados. Cabeça para a esquerda, pés para a direita. Corpo inteiro visível.
```

#### `vitoria` — VICTORY (4 frames)
```
ANIMAÇÃO: VICTORY (comemoração) — 4 frames.
1. Relaxando a guarda.
2. Começando a comemorar, braço subindo.
3. Pose de vitória com a personalidade do personagem.
4. Mantendo a pose final.
Pode ficar mais de frente que as outras, mas NÃO inventar roupa, objeto, capa ou acessório novo.
```

#### `derrota` — DEFEAT (2 frames)
```
ANIMAÇÃO: DEFEAT (derrotado em pé, por tempo) — 2 frames.
1. Tronco caído para a frente, braços soltos, expressão abatida.
2. Cabeça mais baixa, postura de cansaço.
Continua em pé, não cai no chão.
```

### Especiais (quando o personagem tiver)

Especial e super **podem ter efeitos** (fogo, energia, objetos), mas as regras do Bloco B continuam: fundo chapado, frames separados, sem texto.

#### `especial` — ESPECIAL (meia barra, 6 a 10 frames)
```
ANIMAÇÃO: ESPECIAL "[NOME DO GOLPE]" — [N] frames.
[Descrever frame a frame: preparação → golpe/efeito → recuperação.]
Os efeitos (energia, fogo, objetos) podem aparecer, na cor [COR DO EFEITO], mas ficam dentro do espaço de cada frame e não encostam no frame vizinho.
Último frame: personagem de volta à posição de luta.
```

#### `super` — SUPER (barra cheia, 8 a 12 frames)
```
ANIMAÇÃO: SUPER "[NOME DO GOLPE]" — [N] frames.
[Descrever frame a frame: carga de energia → golpe máximo → efeito final.]
Efeitos grandes permitidos, na cor [COR DO EFEITO].
Se precisar de 2 linhas, faça 2 linhas organizadas em grade, com o mesmo espaço vazio entre todos os frames.
Último frame: pose final do golpe.
```

---

## Exemplo completo montado (IDLE) — serve pra qualquer personagem, é só trocar a imagem anexada

```
PERSONAGEM: siga SEMPRE e EXATAMENTE as características da imagem de referência anexada. Ela é a referência visual absoluta do personagem.
O personagem deve ser IDÊNTICO à referência em todos os frames:
- mesmo rosto, mesmo cabelo, mesma barba, mesmo tom de pele;
- mesma roupa, mesmas cores, mesmas estampas e logos, no mesmo lugar;
- mesmo calçado;
- mesmos acessórios (óculos, correntes, relógio, boné etc.);
- mesmas tatuagens e marcas;
- mesma altura, mesmo porte e mesma proporção corporal.
Não adicionar, remover ou trocar nenhuma peça de roupa, acessório ou detalhe. Não inventar nada que não esteja na referência.

ANIMAÇÃO: IDLE (parado em guarda, respirando) — 4 frames em loop.
1. Posição de luta neutra, guarda alta, pernas afastadas.
2. Corpo sobe levemente na respiração.
3. Pequeno movimento de tronco e ombros.
4. Volta quase à posição 1 (para o loop emendar).
Pés fixos no mesmo lugar em todos os frames. Movimento sutil.

REGRAS TÉCNICAS DA SPRITE SHEET (obrigatórias):
- Pixel art 16-bit real, pixels nítidos, estilo arcade clássico de jogo de luta dos anos 90. Sem anti-aliasing borrado, sem estilo 3D, sem pintura realista.
- VISÃO LATERAL PURA (perfil) em todos os frames. Personagem olhando para a DIREITA. Nunca de frente, nunca de costas, nunca 3/4.
- FUNDO: uma única cor sólida e chapada, verde-limão puro (#00FF00), igual em toda a imagem. Sem degradê, sem textura, sem vinheta, sem cenário.
- SEM SOMBRA NO CHÃO, sem linha de chão, sem reflexo.
- SEM TEXTO: nenhum número, legenda, título, seta ou marca d'água.
- Frames em UMA LINHA horizontal, da esquerda para a direita, na ordem da animação.
- ESPAÇO VAZIO entre os frames: nenhum frame pode encostar no outro (nem braço, nem perna, nem efeito). Deixe um vão de fundo limpo entre cada boneco.
- Mesma escala em todos os frames: o personagem tem exatamente a mesma altura e o mesmo tamanho de cabeça, mãos e pés em todos os frames.
- Os pés de todos os frames apoiados na MESMA linha de base (exceto quando a animação diz que o personagem está no ar).
- Corpo inteiro visível em todos os frames, nada cortado pela borda da imagem.
- Exatamente o número de frames pedido. Nem mais, nem menos.
- Imagem final em formato paisagem (horizontal), alta resolução.
```

---

## Tabela de entrega

Salve cada sheet como `_sheet.png` (ou `.jpg`) em `assets/sprites/lutadores/<personagem>/frames/<pasta>/`.

| Pasta | Animação | Frames | Status no jogo |
|---|---|---|---|
| `parado` | Idle | 4 | ✅ já usa |
| `andar-frente` | Andar pra frente | 6 | ✅ |
| `andar-tras` | Andar pra trás | 6 | ✅ |
| `pular` | Pulo | 6 | ✅ |
| `mortal-frente` | Mortal pra frente | 6 | ⭐ novo — entra no jogo quando chegar |
| `mortal-tras` | Mortal pra trás | 6 | ⭐ novo |
| `agachar` | Agachar | 3 | ✅ |
| `defesa` | Defesa | 2 | ✅ |
| `soco-fraco` | Soco fraco | 3 | ✅ |
| `soco-forte` | Soco forte | 4 | ✅ |
| `chute-fraco` | Chute fraco | 3 | ✅ |
| `chute-forte` | Chute forte | 4 | ✅ |
| `soco-fraco-ar` | Soco fraco no ar | 3 | ⭐ novo |
| `soco-forte-ar` | Soco forte no ar | 4 | ⭐ novo |
| `chute-fraco-ar` | Chute fraco no ar | 3 | ⭐ novo |
| `chute-forte-ar` | Voadora | 4 | ⭐ novo |
| `dano` | Levando golpe | 3 | ✅ |
| `queda` | Derrubado | 4 | ✅ |
| `levantar` | Levantando | 4 | ✅ |
| `ko` | Nocaute | 1 | ✅ |
| `vitoria` | Vitória | 4 | ✅ |
| `derrota` | Derrota | 2 | ✅ |
| `especial` | Especial (meia barra) | 6–10 | ✅ |
| `super` | Super (barra cheia) | 8–12 | ✅ |

**Total: 24 sheets por personagem** (22 + especial e super).

## Checklist antes de mandar uma sheet

- [ ] Fundo de uma cor só, chapado (sem degradê, sem sombra no chão)
- [ ] Nenhum número ou texto na imagem
- [ ] Nenhum boneco encostando no outro
- [ ] De lado, olhando pra direita, em todos os frames
- [ ] Roupa, calçado e acessórios iguais à referência em todos os frames
- [ ] Número de frames certo
