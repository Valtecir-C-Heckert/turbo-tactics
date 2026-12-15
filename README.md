# Turbo Tactics (Godot 4.3+)

Jogo de **Autochess estilo TFT** com **carros icônicos** em uma **pista de corrida 2D** com Pit Lane (Box), feito em **Godot 4.3+ (GDScript)**.

## O que mudou nesta versão Godot

- **Pista de Corrida de verdade:** grid horizontal com asfalto, zebras vermelhas e brancas, barreiras de pneus, caixas de largada estilo F1, linha de chegada quadriculada e **Pit Lane (8 Boxes + área de venda)** logo abaixo do muro.
- **UI 100% limpa sem nada tampando a pista:** barra superior fina de telemetria (com feed de status integrado), colunas laterais fora da pista (Sinergias à esquerda, Telemetria / Medidor de Dano à direita) e loja TFT no rodapé.
- **12 carros icônicos com silhuetas únicas e poderes táticos de pista + combate:**
  - **Kombi Oficina** — *Pit-Stop Relâmpago* (zona de cura + recarga de Nitro no asfalto)
  - **Fusca Baja** — *Rampa de Salto* (pula por cima da linha de frente direto na backline inimiga!)
  - **Opala SS 6Cil** — *Poça de Óleo* (derrama óleo que reduz velocidade em 45% + dano contínuo)
  - **Lancer Evo** — *Cortina de Cascalho* (rajada de pedras em cone)
  - **Guincho Pesado** — *Gancho de Reboque* (puxa o inimigo mais distante da pista com corrente + stun!)
  - **Supra MK4 Drift** — *Rastro em Chamas* (drift deixando poça de fogo queimando a pista)
  - **Camaro Dragster** — *Rajada de Escapamento* (jato flamejante perfurante por toda a raia)
  - **DeLorean 88** — *Dobra 88 MPH* (Pulso EMP paralisante em área)
  - **Skyline R34** — *Cortina Bi-Turbo* (nuvem de fumaça acelerando aliados + dano)
  - **Interceptor V12** — *Bateria de Mísseis* (3 mísseis teleguiados explosivos)
  - **F1 Monoposto** — *Asa DRS Supersônica* (ativa DRS + rajada dupla perfurante)
  - **Bugatti Hyper** — *Hyper-Vácuo* (escudo de carbono + puxa inimigos pro centro + onda de choque)

## Como abrir e jogar no Godot

1. Clone ou atualize o repositório no seu PC:
   ```bash
   git clone https://github.com/Valtecir-C-Heckert/turbo-tactics.git
   ```
   *(Se já clonou antes, rode `git pull` dentro da pasta)*
2. Abra o **Godot 4.3 ou superior** (`4.3`, `4.4+`).
3. Clique em **Importar**, selecione o arquivo `project.godot` dentro da pasta `turbo-tactics` e aperte **F5** para jogar!

## Atalhos

- `D` — Atualizar loja (`2g`)
- `F` — Comprar `+4 XP` (`4g`)
- `Espaço` — Iniciar Largada (Combate)
- `E` — Vender carro selecionado
- **Arrastar** ou **Duplo-clique** — Move carros entre o Box (Pit Lane) e o Grid de Largada
