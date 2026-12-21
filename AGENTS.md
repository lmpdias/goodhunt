# AGENTS.md: GoodHunt

Regras para qualquer agente (Claude, Copilot ou outro) que trabalhe neste repositório.

## O que é

PWA de caça ao tesouro por GPS. O organizador marca postos num mapa e associa a cada um uma pergunta de escolha múltipla. O jogador só vê o posto atual; quando chega lá e acerta, o servidor revela o seguinte, até ao tesouro. A classificação ordena quem terminou primeiro, pela hora do servidor.

O conceito, os desafios e o estado do projeto estão em [docs/projeto.md](docs/projeto.md). A instalação e a publicação estão no [README.md](README.md).

## Estrutura

| Ficheiro | Função |
| :---- | :---- |
| `index.html` | A app inteira: HTML, CSS e JavaScript num só ficheiro, sem build. Leaflet (com o plugin leaflet-rotate) e Supabase JS vêm de CDN. |
| `supabase.sql` | Tabelas e funções RPC do servidor. Tem de ser sempre igual ao que está aplicado no Supabase. |
| `sw.js` | Service worker: página da rede primeiro (para as versões novas chegarem), cópia para abrir sem rede e mosaicos do mapa já vistos. Nunca descarrega zonas por antecipação. |
| `.github/workflows/manter-supabase-ativo.yml` | Pedido diário ao Supabase para o plano Free não entrar em pausa. |
| `manifest.webmanifest` | Nome, cores e ícones para instalar a app no telemóvel. |
| `icons/` | Logótipo do ecrã inicial (`logo.webp`), favicon e ícones de instalação. Os PNG saem dos SVG; se mudares um SVG, gera de novo os PNG. |
| `docs/projeto.md` | Conceito, viabilidade, estado e próximos passos. |
| `docs/versoes.md` | Regras de numeração e histórico das versões. |
| `docs/prints/` | Capturas de ecrã do organizador e do jogador. |

## Regras

- **Publicação:** o GitHub Pages serve o branch `main` a partir da raiz. O `index.html` tem de ficar na raiz, senão o link https://lmpdias.github.io/goodhunt/ deixa de funcionar. Cada merge no `main` publica em cerca de um minuto.
- **Versão:** cada pull request que muda a app sobe `APP_VERSION` e `APP_DATE` no `index.html` (o número do meio é o número do PR) e acrescenta uma linha ao histórico em [docs/versoes.md](docs/versoes.md). A versão aparece no rodapé do ecrã inicial.
- **Sem build:** nada de bundlers, frameworks nem `node_modules`. Se um dia for preciso, é uma decisão a tomar antes, não durante uma tarefa.
- **Proteção contra batota:** o telemóvel nunca recebe as coordenadas de postos futuros nem a resposta certa. Toda a validação de distância e de resposta acontece nas funções do `supabase.sql`. Qualquer alteração tem de manter isto.
- **Base de dados:** as tabelas não têm políticas RLS de propósito; a app só chama funções `security definer`. Uma função nova tem de ter `set search_path` e `grant execute` explícito para `anon`.
- **Alterações ao `supabase.sql`:** escreve-as de forma a poderem correr outra vez sobre a base existente (`create or replace`, `if not exists`). Depois de aplicar no Supabase, confirma que o ficheiro e a base ficam iguais.
- **Modo demo:** o objeto `API` no `index.html` tem duas implementações, online (Supabase) e demo (localStorage). Uma função nova no servidor precisa do equivalente no modo demo.
- **Língua:** textos da app e documentação em português de Portugal. Nomes de menus de software em inglês.
- **Interface:** tudo alinhado e espaçado de forma uniforme, com tamanhos e espaços em múltiplos de uma unidade de referência (só pontualmente metade dela). A unidade é 8px, na variável CSS `--u`. A CSS anterior ainda não a segue toda; o que for novo ou mexido passa a usá-la. Antes de publicar, mede posições e centros na página.
- **Área do organizador:** fica em `#admin` no próprio `index.html`. Cada organizador entra com nome e PIN (`admin_login`, PIN só em hash) e recebe uma chave de sessão. As outras funções `admin_*` recebem essa chave, obtêm o organizador com `_org` e o jogo com `_org_game` (dono ou super user; quem não é dono só duplica jogos com `allow_copy`), e devolvem `{ error }` em vez de lançar exceção, para que a contagem de PINs errados fique gravada. Uma função `admin_*` nova tem de fazer o mesmo. A posição das equipas (`report_position`) só vai do telemóvel para o servidor e só o organizador a lê.
- **Custos:** só ferramentas e serviços gratuitos (Supabase Free, GitHub Pages, OpenStreetMap).

## Testar

- **Modo demo:** abre o `index.html` num servidor local (por exemplo `npx serve .`), apaga temporariamente o URL e a chave do bloco `CONFIG` liga "Permitir Simular posição" no editor do jogo e usa "Simular posição" para andar no mapa.
- **Servidor:** testa as funções num Postgres local com o papel `anon` antes de aplicar no Supabase.
- Não deixes jogos de teste no Supabase real. Se criares algum, apaga-o no fim.
