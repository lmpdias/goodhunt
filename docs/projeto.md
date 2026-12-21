# GoodHunt: conceito, estado e próximos passos

## Nome

O projeto chamou-se Rasto até 17.12.2026 e passou a GoodHunt. O projeto Supabase e o histórico ainda usam o nome antigo.

## Ideia

O organizador marca uma série de postos num mapa e associa a cada um um desafio. No protótipo, o desafio é uma pergunta de escolha múltipla.

Os jogadores tentam chegar ao primeiro posto pela sua própria orientação, sem routing. Ao chegarem ao local, aparece o desafio. Se acertarem, é revelado o posto seguinte, e assim sucessivamente até ao tesouro.

A plataforma central regista quem termina primeiro.

## Viabilidade

É viável e não é um projeto especialmente difícil. Já existem produtos parecidos, o Actionbound e as Adventure Labs do Geocaching. Convém experimentá-los para perceber o que fazem bem e onde nos podemos diferenciar.

## Opções técnicas (todas gratuitas)

- **App**: uma PWA, ou seja, uma web app instalável que corre em Android e iPhone com um único código. Evita as taxas das lojas (99 €/ano na Apple e 25 € na Google). Só passa a nativa, em Flutter, se o conceito pegar.
- **Mapas**: Leaflet com OpenStreetMap, em vez do Google Maps, que cobra a partir de certo volume.
- **Servidor**: Supabase, no plano Free. Guarda a base de dados e faz a validação.
- **Alojamento**: GitHub Pages.

## Principais desafios

1. **Precisão do GPS.** O erro é de 5 a 15 m ao ar livre e pode passar dos 30 m entre prédios ou em floresta. Por isso, o raio de chegada deve ficar entre 20 e 40 m.
2. **Batota.** O servidor guarda os postos e as respostas, e o telemóvel só recebe o posto atual. Mesmo assim, as apps que falsificam o GPS só se conseguem mitigar, por exemplo detetando saltos de velocidade impossíveis.
3. **Rede no terreno.** A validação no servidor precisa de dados móveis. Em zonas urbanas isso é aceitável.
4. **Ranking.** A ordem de chegada usa a hora do servidor, nunca a do telemóvel.
5. **RGPD.** Os dados de localização exigem consentimento explícito e devem ser apagados no fim do jogo.

## Estado (17.12.2026)

- **Protótipo funcional**: há modo organizador, modo jogador e classificação. Tem modo demo (num só dispositivo) e modo online (Supabase).
- **Servidor testado**: a base de dados foi testada num Postgres local. Confirmou-se a validação de distância, o bloqueio de 30 s após uma resposta errada, a ordem de chegada e que as tabelas não se conseguem ler diretamente.
- **App testada**: a app foi testada de ponta a ponta num telemóvel simulado.
- **Servidor online**: o projeto Supabase `rasto` (nome antigo, Paris, plano Free) foi criado e configurado em 15.10.2026. Um jogo de teste correu no servidor real e as tabelas estão fechadas ao público. A app já está ligada a este projeto.
- **App publicada**: está em https://lmpdias.github.io/goodhunt/ e o código em https://github.com/lmpdias/goodhunt. Em 15.10.2026 correu um jogo completo a partir da app publicada contra o Supabase real, e o mapa OpenStreetMap carrega.
- **Retomar um jogo (18.12.2026)**: o progresso fica no servidor e o telemóvel guarda a chave de cada jogo. Ao abrir a app a meio de um jogo, vai direto ao mapa. Voltar a entrar com o mesmo código retoma o jogo em vez de criar outro jogador. Sem rede, a chave não se apaga. Cada jogador recebe um código de recuperação de 4 caracteres que, com o nome e o código do jogo, retoma o jogo noutro telemóvel ou browser.
- **Por testar**: o GPS real num telemóvel, no terreno.
- **Área do organizador (18.12.2026)**: o ecrã inicial tem um link para https://lmpdias.github.io/goodhunt/#admin, protegido por PIN. Lista todos os jogos e deixa criar, editar, duplicar com outro nome (e, opcionalmente, com o percurso invertido), ver a classificação, apagar e acompanhar ao vivo (mapa com os postos descobertos por cada equipa e a última posição das equipas). O PIN é validado no servidor e bloqueia 5 minutos após 5 tentativas erradas.
- **Hint, Conclusão e pontos (18.12.2026)**: o campo da Pergunta no editor é maior e os endereços escritos na pergunta, no Hint e na Conclusão ficam clicáveis e abrem noutra janela. Cada posto pode ter um Hint (pista que o jogador abre se quiser, com um custo em pontos definido no posto e que pode deixar a pontuação negativa) e uma Conclusão (texto mostrado depois de acertar, antes de o posto seguinte aparecer no mapa). Pontuação: cada posto define quanto vale acertar e quanto desconta cada resposta errada (por omissão 5 e 2), e a pontuação pode ficar negativa. A pontuação aparece no mapa do jogador, no fim, na classificação e no acompanhamento; a ordem da classificação continua a ser a de chegada.
- **Sem rede (18.12.2026)**: um service worker (`sw.js`) guarda a app e os mosaicos do mapa que o telemóvel já mostrou, por isso a app abre sem rede, no último posto que o servidor deu. Uma resposta dada sem rede fica guardada e segue sozinha quando a rede volta; quem a valida continua a ser o servidor, e a hora que conta é a de chegada ao servidor. A pergunta de um posto só aparece sem rede se já tinha chegado antes. Uma barra no mapa diz "Sem rede" ou "Ligado". A zona do jogo não se descarrega por antecipação: as regras do OpenStreetMap proíbem-no e revelaria onde ficam os postos seguintes.
- **Supabase sempre ativo (18.12.2026)**: a tarefa `.github/workflows/manter-supabase-ativo.yml` faz um pedido diário ao servidor para o plano Free não entrar em pausa; se falhar, o GitHub avisa por email. A área do organizador mostra o estado do servidor e, se estiver parado, um link para o reativar no painel do Supabase (a app não o consegue reativar sozinha).
- **Mapa e equipas (21.12.2026)**: o mapa roda com dois dedos e tem uma bússola que, tocada, põe o norte para cima e, arrastada para os lados, roda o mapa (plugin leaflet-rotate). Um botão põe o mapa em ecrã completo e esconde os menus; o jogador fica só com a distância ao posto, que passa a "Cheguei! Abrir desafio" dentro do raio. No Ao vivo, o organizador exclui uma equipa; nos telemóveis dela o jogo fecha. Criar um jogo passou a exigir o PIN no servidor (antes, qualquer pessoa com a chave pública da app o podia fazer) e a função antiga `admin_game` foi apagada.
- **Vários organizadores (21.12.2026)**: cada organizador entra com nome e PIN (6 a 12 algarismos, guardado em hash, bloqueio de 5 minutos por organizador) e só vê e mexe nos seus jogos. O Luís é o super user: vê e edita todos os jogos, cria organizadores com um PIN provisório, dá PINs novos e apaga organizadores (os jogos passam para ele). Os jogos que já existiam passaram para ele. Cada organizador muda o seu PIN. Um jogo com "Permitir duplicar" aparece aos outros organizadores, que só o podem duplicar: a cópia leva só a fonte (nome, raio e postos) e fica deles. Optou-se por uma tabela própria em vez do Supabase Auth, que obrigaria a um email por organizador.
- **Ficou por fazer no protótipo**: a opção "Simular posição" só aparece nos jogos em que o organizador a liga no editor.

## Próximos passos

1. Fazer um jogo de teste com dois telemóveis, no terreno.
2. Detetar no servidor saltos de posição impossíveis.
3. Teste de campo com um grupo maior.
