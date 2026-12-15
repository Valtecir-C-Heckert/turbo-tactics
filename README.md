# Turbo Tactics

Um jogo de **Autochess estilo TFT (Teamfight Tactics)** com carros em uma arena hexagonal 2D neon, feito em **TypeScript + Vite + HTML5 Canvas**.

## Funcionalidades

- **16 carros únicos** divididos em 4 tiers de custo (`1g` a `4g`), com 6 chassis distintos desenhados proceduralmente em top-down 2D (`coupe`, `muscle`, `truck`, `f1`, `buggy`, `cyber`).
- **8 sinergias TFT** (4 Montadoras + 4 Funções):
  - **Montadoras:** JDM Drift, Muscle V8, Cyber Neon, Off-Road
  - **Funções:** Tanque, Sniper, Nitro, Demolidor
- **Upgrade automático 3 iguais:** 3 carros `★` viram `★★`; 3 carros `★★` viram `★★★`.
- **Economia completa:** ouro por rodada, juros (+1g a cada 10g, até +5g), sequência de vitórias/derrotas, compra de XP, reroll e trava de loja.
- **Combate em tempo real:** movimentação suave com marcas de pneu, projéteis, 10 tipos de habilidades (Turbo, Escudo, Pulso EMP, Drift 360°, Feixe de Plasma, Mísseis Teleguiados, Impacto Sísmico, etc.), velocidade `1x/2x`, Medidor de Dano ao vivo e áudio sintetizado via Web Audio API.

## Como rodar localmente

```bash
git clone https://github.com/Valtecir-C-Heckert/turbo-tactics.git
cd turbo-tactics
npm install
npm run dev
```

Abra o endereço exibido pelo Vite no navegador (geralmente `http://localhost:5173`).

## Atalhos

- `D` — Atualizar loja (`2g`)
- `F` — Comprar XP (`4g`)
- `Espaço` — Iniciar combate
- `E` — Vender carro selecionado
- **Duplo-clique** em um carro — Move rapidamente entre o Box e a Arena
