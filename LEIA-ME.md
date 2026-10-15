# Rasto: protótipo de caça ao tesouro

Dois ficheiros fazem tudo: `index.html` (a app) e `supabase.sql` (o servidor).

## 1. Modo demo (opcional)

Se apagares o URL e a chave do bloco `CONFIG`, a app arranca em modo demo: tudo fica guardado no próprio telemóvel. Serve para experimentar o fluxo completo de organizar, jogar e ver a classificação, mas organizador e jogadores têm de usar o mesmo aparelho.

O GPS do browser só funciona em HTTPS, por isso publica primeiro no GitHub Pages (passo 3) e abre o link no telemóvel. Em casa, liga "Simular posição" e toca no mapa para "andar" até aos postos.

## 2. Jogar em grupo (modo online): já configurado

- **Projeto Supabase**: `rasto`, na organização lmpdias@gmail.com, região Paris, plano Free.
- **Painel**: https://supabase.com/dashboard/project/owbfigwczmvgwrbrnhfy
- **Ligação**: o bloco `CONFIG` do `index.html` já tem o URL e a chave pública. Assim que a app é aberta, arranca em modo online.
- **Base de dados**: o conteúdo de `supabase.sql` já foi aplicado.

Se um dia precisares de recriar tudo noutro projeto, segue estes passos:

1. Cola `supabase.sql` em **SQL Editor** e carrega em **Run**.
2. Copia o **Project URL** e a chave **anon** de **Project Settings > API** para o bloco `CONFIG`.

A chave anon pode ficar à vista no código. Os jogadores só conseguem chamar as funções do jogo e nunca leem as tabelas.

O painel do Supabase mostra dois avisos de segurança. O primeiro, "RLS Enabled No Policy", é intencional: não há políticas porque ninguém lê as tabelas diretamente. O segundo, "Public Can Execute SECURITY DEFINER Function", também é intencional, porque são essas as funções que a app chama.

No plano Free, o Supabase pausa os projetos que passam uma semana sem atividade. Antes de um evento, abre o painel e carrega em **Restore** se o projeto estiver pausado.

## 3. Publicar no telemóvel (GitHub Pages, gratuito)

1. Em github.com, cria um repositório público (ex.: `rasto`) e faz **Add file > Upload files** do `index.html`.
2. Em **Settings > Pages**, escolhe **Deploy from a branch**, branch `main`, pasta `/ (root)`, e carrega em **Save**.
3. Ao fim de um minuto a app fica em `https://<utilizador>.github.io/rasto/`.
4. No telemóvel, usa **Add to Home Screen** para a ter como app.

## Como funciona a proteção contra batota (modo online)

- O telemóvel nunca recebe as coordenadas de todos os postos. Recebe só as do posto atual.
- O servidor mede a distância antes de mostrar a pergunta e volta a medir antes de aceitar a resposta.
- A resposta certa nunca sai do servidor. Uma resposta errada bloqueia o jogador durante 30 segundos, para que não possa tentar todas as opções seguidas.
- O ranking usa a hora do servidor, não a do telemóvel.

## Limites deste protótipo

- **Simulação de posição**: a opção "Simular posição" existe para testes e tem de ser retirada antes de um evento real. Mesmo sem ela, apps que falsificam o GPS continuam a funcionar.
- **Sem contas**: os jogadores entram só com um nome.
- **Classificação**: atualiza de 5 em 5 segundos, sem tempo real "push".
- **Mapa offline**: o mapa precisa de rede para carregar.
