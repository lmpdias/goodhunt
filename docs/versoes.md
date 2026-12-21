# Versões

A versão aparece no rodapé do ecrã inicial, com a data da publicação. Serve para saber se o telemóvel já está a ver a última publicação: o GitHub Pages guarda a página em cache até 10 minutos.

A app também pede a página publicada sem cache ao abrir. Se a versão publicada for outra, o rodapé mostra "Há uma versão nova: atualizar".

## Regras

- A versão está em `APP_VERSION` e a data em `APP_DATE`, no início do script do `index.html`. São o único sítio onde se mudam.
- Cada pull request que muda a app sobe a versão. O número do meio é o número do pull request: o PR #14 publica a 1.14.0.
- Uma correção a seguir, no mesmo dia e sem PR novo, sobe só o último número (1.14.1).
- Cada versão nova acrescenta uma linha no topo da lista abaixo.

## Histórico

| Versão | Data | O que mudou |
| :---- | :---- | :---- |
| 1.29.0 | 21/12/2026 | Vários super users: ao criar um organizador há a caixa "Super user", e em Organizadores › Gerir um super user torna outro organizador super user ou tira-lhe o papel (não o próprio). Um super user só se apaga depois de perder o papel. O super user principal (luis.dias) não perde o papel, não recebe PIN novo de outros e não se apaga. |
| 1.28.0 | 21/12/2026 | Ecrã inicial: cada jogo da lista mostra o organizador ("de luis.dias · 5 postos"), para distinguir jogos com o mesmo nome. |
| 1.27.0 | 21/12/2026 | Vários organizadores: cada um entra com nome e PIN (6 a 12 algarismos, guardado em hash) e só vê e mexe nos seus jogos. O super user vê e edita todos e gere os organizadores (criar, PIN novo, apagar; os jogos de quem é apagado passam para ele). Mudar PIN. "Permitir duplicar" em cada jogo: os outros organizadores duplicam só a fonte do jogo. |
| 1.26.0 | 21/12/2026 | Mapa: rodar com dois dedos, bússola para rodar e voltar ao norte, e botão de ecrã completo que esconde os menus (o jogador fica com a distância ao posto). Ao vivo: excluir uma equipa. Criar jogos passa a exigir o PIN no servidor. |
| 1.25.0 | 18/12/2026 | Sem rede: a app abre no último posto, o mapa já visto fica guardado e uma resposta dada sem rede segue quando a rede volta. Barra "Sem rede"/"Ligado" no mapa. Área do organizador mostra o estado do servidor, com link para o reativar; tarefa diária no GitHub para o Supabase não entrar em pausa. |
| 1.24.0 | 18/12/2026 | Juntar-me a uma equipa só com o código da equipa; o nome deixa de chegar. O código só o veem a própria equipa e o organizador. |
| 1.23.0 | 18/12/2026 | Classificação aberta pela área do organizador mostra o código de cada equipa entre parênteses. |
| 1.22.0 | 18/12/2026 | Equipa: escreve o código ou o nome e carrega em Juntar-me, ou carrega em Criar equipa para receber logo código e nome aleatórios (o nome muda-se com OK). Depois o teu nome e Entrar. |
| 1.21.0 | 18/12/2026 | Entrar no jogo pela ordem: jogo, equipa (criar ou juntar-se), nome do jogador. |
| 1.20.0 | 18/12/2026 | Equipas com vários jogadores: quem entra cria uma equipa ou junta-se a uma com o código da equipa, cada um com o seu nome. No Ao vivo aparece cada jogador no mapa, com a cor da equipa, e quem acertou cada posto. |
| 1.19.0 | 18/12/2026 | Equipa em vários telemóveis: cada resposta e Hint diz a que posto se refere, e os telemóveis da equipa atualizam sozinhos a cada 5 segundos. Código de recuperação de cada equipa no Ao vivo. |
| 1.18.0 | 18/12/2026 | Botão para terminar o jogo a meio e para o fechar no fim; entrar outra vez num jogo já terminado começa um jogo novo. |
| 1.17.0 | 18/12/2026 | Custo para abrir a Hint em cada posto; a classificação mostra em que tentativa cada equipa acertou cada posto e se abriu a Hint. |
| 1.16.0 | 18/12/2026 | "Simular posição" só nos jogos em que o organizador a liga no editor (desligada por defeito). |
| 1.15.0 | 18/12/2026 | Ecrã inicial com a lista de jogos a decorrer (o organizador escolhe no editor quais aparecem) e sem os atalhos de classificação, que estão na área do organizador. |
| 1.14.0 | 18/12/2026 | Versão e data no rodapé do ecrã inicial, com aviso quando há uma versão nova publicada. |
| 1.13.0 | 18/12/2026 | Editor de postos só fecha pelos botões e pergunta se grava. |
| 1.12.0 | 18/12/2026 | Pontos definidos em cada posto. |
| 1.11.0 | 18/12/2026 | Hint, Conclusão, links clicáveis e pontos por posto. |
| 1.10.0 | 18/12/2026 | Ações de cada jogo numa só linha. |
| 1.9.0 | 18/12/2026 | Ícones nos botões. |
| 1.8.0 | 18/12/2026 | Inverter o percurso: só o sentido ou o sentido e os postos. |
| 1.7.0 | 18/12/2026 | Tema claro e mais limpo. |
| 1.6.0 | 18/12/2026 | Novo texto de entrada: Segue as pistas, encontra o tesouro. |
| 1.5.0 | 18/12/2026 | Retomar um jogo interrompido e nome no cartão Jogar. |
| 1.4.0 | 18/12/2026 | Área do organizador: acompanhar cada jogo no mapa. |
| 1.3.0 | 18/12/2026 | Logótipo no ecrã inicial, favicon e ícones para instalar a app. |
| 1.2.0 | 18/12/2026 | Área do organizador: listar, editar, duplicar e apagar jogos com PIN. |
| 1.1.0 | 17/12/2026 | Nome mudado de Rasto para GoodHunt e repositório arrumado. |
| 1.0.0 | 15/10/2026 | Protótipo: app PWA, base de dados Supabase e instruções. |

As versões anteriores à 1.14.0 foram numeradas depois, a partir do histórico do repositório; não aparecem na app.
