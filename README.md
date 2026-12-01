# LEGADO — o jogo

Jogo de luta 2D (estilo 16 bits) com artistas da cena de Fortaleza vestindo LGD.
Prazo da v1: 18/12 (EXPOFAVELA).

## Estrutura

```
legado/
├── assets/
│   ├── sprites/
│   │   ├── lutadores/<personagem>/   ← 13 jogáveis
│   │   ├── bosses/<boss>/            ← 3 bosses do topo da torre
│   │   ├── efeitos/                  ← impactos, ondas sonoras, faíscas
│   │   └── _modelos/                 ← sprite base / testes de estilo
│   ├── cenarios/<local>/             ← um por local (ex.: caponga)
│   ├── audio/musica · audio/efeitos
│   └── ui/botoes-celular · ui/fontes · ui/logo
├── src/                              ← código do jogo (vem depois)
├── docs/                             ← conceito, cronograma, decisões
└── qrcode/                           ← QR final apontando pro link
```

### Dentro de cada personagem

```
<personagem>/
├── ficha.md          ← o que faz na cena, visual LGD, habilidades, checklist
├── _referencias/     ← fotos reais (corpo inteiro, frente/lado, roupa LGD)
├── retrato/          ← arte grande da tela de seleção
└── frames/
    ├── parado  andar-frente  andar-tras  pular  agachar
    ├── soco-fraco  soco-forte  chute-fraco  chute-forte  defesa
    ├── dano  queda  levantar  ko  vitoria  derrota
    └── especial  super          ← depois
```

Em cada pasta de animação:
- `_sheet.jpg`: a sprite sheet original gerada pela IA (não mexer)
- `natsu_soco-forte_01.png`, `_02.png`…: os frames recortados, fundo transparente

Os prompts usados para gerar as sheets do Natsu estão em `docs/prompts-sprites-basicos.txt`.
Use os mesmos prompts para os outros lutadores, assim todos ficam no mesmo padrão.

## Convenções

- **Nomes de arquivo:** minúsculo, sem acento, com número do frame
  → `frames/soco-forte/natsu_soco-forte_01.png`, `_02.png`, ...
- **Formato:** PNG com fundo transparente.
- **Tamanho:** todos os lutadores na mesma escala (definir no teste do 1º personagem).
- **Direção:** sempre desenhar virado para a **direita**; o jogo espelha.
- **Poucos frames:** 2–4 por animação no início (estilo SF2), dá pra aumentar depois.
- **Cenários:** criar uma pasta por local com `_referencias/` dentro, igual à Caponga.
