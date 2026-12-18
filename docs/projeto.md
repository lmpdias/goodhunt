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
- **Ficou por fazer no protótipo**: a função `admin_game` existe no servidor e no cliente, mas nenhum ecrã a usa, por isso o organizador não consegue reabrir nem editar um jogo publicado. A app não tem manifest nem service worker, logo não instala como PWA a sério e o mapa não funciona sem rede. A opção "Simular posição" está visível para todos os jogadores.

## Próximos passos

1. Fazer um jogo de teste com dois telemóveis, no terreno.
2. Ecrã "Os meus jogos" para o organizador reabrir e editar um jogo publicado.
3. Esconder "Simular posição" atrás de um modo de teste e detetar no servidor saltos de posição impossíveis.
4. Manifest e service worker, para instalar como PWA e guardar a interface e o mapa já visto.
5. Teste de campo com um grupo maior.
