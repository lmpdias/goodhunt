# GoodHunt: protótipo de caça ao tesouro

Dois ficheiros fazem tudo: `index.html` (a app) e `supabase.sql` (o servidor).

O conceito e o estado do projeto estão em [docs/projeto.md](docs/projeto.md). As regras para agentes (Claude, Copilot) estão no [AGENTS.md](AGENTS.md).

![Organizador](docs/prints/prints_organizador.png)
![Jogador](docs/prints/prints_jogador.png)

## 1. Modo demo (opcional)

Se apagares o URL e a chave do bloco `CONFIG`, a app arranca em modo demo: tudo fica guardado no próprio telemóvel. Serve para experimentar o fluxo completo de organizar, jogar e ver a classificação, mas organizador e jogadores têm de usar o mesmo aparelho.

O GPS do browser só funciona em HTTPS, por isso publica primeiro no GitHub Pages (passo 3) e abre o link no telemóvel. Em casa, liga "Permitir Simular posição" no editor do jogo, depois "Simular posição" no mapa do jogador, e toca no mapa para "andar" até aos postos.

## 2. Jogar em grupo (modo online): já configurado

- **Projeto Supabase**: `rasto` (nome antigo do projeto), região Paris, plano Free.
- **Painel**: https://supabase.com/dashboard/project/owbfigwczmvgwrbrnhfy
- **Ligação**: o bloco `CONFIG` do `index.html` já tem o URL e a chave pública. Assim que a app é aberta, arranca em modo online.
- **Base de dados**: o conteúdo de `supabase.sql` já foi aplicado.

Se um dia precisares de recriar tudo noutro projeto, segue estes passos:

1. Cola `supabase.sql` em **SQL Editor** e carrega em **Run**.
2. Copia o **Project URL** e a chave **anon** de **Project Settings > API** para o bloco `CONFIG`.

A chave anon pode ficar à vista no código. Os jogadores só conseguem chamar as funções do jogo e nunca leem as tabelas.

O painel do Supabase mostra dois avisos de segurança. O primeiro, "RLS Enabled No Policy", é intencional: não há políticas porque ninguém lê as tabelas diretamente. O segundo, "Public Can Execute SECURITY DEFINER Function", também é intencional, porque são essas as funções que a app chama.

No plano Free, o Supabase pausa os projetos que passam uma semana sem atividade. Para isso não acontecer, a tarefa do GitHub **Manter o Supabase ativo** (`.github/workflows/manter-supabase-ativo.yml`) faz um pedido por dia ao servidor; corre sozinha e também se pode correr à mão em **Actions**. Se o servidor não responder, a tarefa falha e o GitHub avisa por email. A área do organizador mostra o estado do servidor e, se estiver parado, um botão para o painel do Supabase, onde se carrega em **Resume project**.

## 3. Publicação: já feita (GitHub Pages)

- **App**: https://lmpdias.github.io/goodhunt/
- **Código**: https://github.com/lmpdias/goodhunt

Cada alteração enviada para o branch `main` atualiza a app em cerca de um minuto.

No telemóvel, abre o link e usa **Add to Home Screen** (iPhone, no Safari) ou **Install app** (Android, no Chrome) para a teres como app.

## Área do organizador

O botão **Área do organizador** no ecrã inicial abre https://lmpdias.github.io/goodhunt/#admin. Pede o nome do organizador e o PIN e mostra os jogos dele, com **Ao vivo**, **Editar**, **Duplicar**, **Ranking** e **Apagar**, e o botão **Criar jogo novo**.

- **Organizadores**: cada um entra com o nome e um PIN de 6 a 12 algarismos, guardado no servidor só em hash. Depois de 5 PINs errados seguidos, esse organizador fica bloqueado 5 minutos; os outros continuam a entrar. Cada organizador só vê e mexe nos seus jogos.
- **Super users** (o primeiro é o Luís): vê e edita os jogos de todos e, em **Organizadores**, cria organizadores com um PIN provisório (com a caixa **Super user**, o novo também é super user) e, em **Gerir**, dá um PIN novo a quem se esqueceu, torna outro organizador super user ou tira-lhe o papel, e apaga organizadores (os jogos deles passam para quem apaga). Ninguém muda o próprio papel; um super user só se apaga depois de perder o papel. O super user principal (o Luís, `luis.dias`) não pode perder o papel, receber um PIN novo de outro super user nem ser apagado. Na primeira vez entra com o PIN antigo da área do organizador e a app pede logo um PIN novo.
- **Mudar PIN**: no topo da lista de jogos. Quem entra com um PIN provisório tem de o mudar antes de continuar.
- **Permitir duplicar** (no editor): os outros organizadores veem o jogo na lista deles, marcado "de" quem o criou, e só o podem duplicar. A cópia leva só o nome, o raio e os postos, fica de quem a fez e começa escondida do ecrã inicial.
- **Editar**: o código do jogo mantém-se. Quem está a meio continua a partir do posto em que está, já com os postos novos.
- **Acompanhar**: abre um mapa com os postos e, em cada um, quantas equipas já o descobriram (toca no posto para ver quais e a que horas). Mostra também a última posição de cada equipa, que a app do jogador envia de 10 em 10 segundos enquanto está no mapa. O mapa atualiza a cada 5 segundos; uma equipa que não envia posição há mais de 2 minutos aparece esbatida.
- **Lista no ecrã inicial**: os jogos aparecem em "Jogos a decorrer", no cartão Jogar, com o organizador e o código. No editor, desliga "Mostrar na lista de jogos do ecrã inicial" para um jogo privado; só entra quem tiver o código.
- **Duplicar**: cria uma cópia com os mesmos postos, um código novo e nenhum jogador nem resultado. Em **Percurso** podes escolher inverter a cópia (ver abaixo).
- **Inverter** (no editor e ao duplicar): o percurso passa a começar no último posto. **Inverter sentido** troca só a ordem dos locais e as perguntas ficam na mesma sequência, por isso a pergunta do Posto 1 passa para o local do antigo último posto. **Inverter sentido e postos** troca a ordem e cada pergunta vai com o seu local. No editor, a inversão só fica gravada depois de carregar em **Guardar**.
- **Modo demo**: os organizadores ficam guardados no dispositivo. Na primeira vez entra-se como `Luís` com o PIN `1234`, e a app pede logo um PIN novo.

## Como funciona a proteção contra batota (modo online)

- O telemóvel nunca recebe as coordenadas de todos os postos. Recebe só as do posto atual.
- O servidor mede a distância antes de mostrar a pergunta e volta a medir antes de aceitar a resposta.
- A resposta certa nunca sai do servidor. Uma resposta errada tira os pontos definidos no posto (por omissão, acertar vale 5 e cada erro tira 2) e bloqueia o jogador durante 30 segundos, para que não possa tentar todas as opções seguidas.
- O ranking usa a hora do servidor, não a do telemóvel.

## Limites deste protótipo

- **Simulação de posição**: "Simular posição" só aparece nos jogos em que o organizador a liga no editor (desligada por defeito). Desliga-a antes de um evento real. Mesmo sem ela, apps que falsificam o GPS continuam a funcionar: o servidor não distingue uma posição verdadeira de uma falsa.
- **Sem contas**: os jogadores entram só com um nome.
- **Classificação**: atualiza de 5 em 5 segundos, sem tempo real "push".
- **Mapa offline**: sem rede só aparecem as partes do mapa que o telemóvel já mostrou. As regras do OpenStreetMap não deixam descarregar zonas por antecipação.
