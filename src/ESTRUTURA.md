# Estrutura do Liga Pontos

Codigo principal: index.html (liga tudo) + src/supabase-cloud.ts (integracao).

- tabuleiros/ geracao dos desenhos, pedras, paredes
- fases/ campanha, mundos, chefes, fase do dia
- regras/ vitoria 100%, cruzamento que quebra, estrela dourada
- dificuldade/ tamanho e pares por nivel
- modos/ Corrida, Duelo local, Duelo online
- salvamento/ save local + conta (Supabase)
- loja/ itens, cosmeticos, bau
- conquistas/ 34 conquistas e titulos
- amigos/ nick, presentes, notificacoes, presenca
- integracao/ Supabase, login Google
- ranking/ campanha e Corrida
- duelo-online/ salas, revanche, contagem
- visual/ design NES, telas, pop-ups
- sons/ musica lofi, efeitos, vibracao
- textos/ News, mensagens, e-mails
- config/ ajustes do jogador
- medicao/ Sentry, contagem de aberturas
- testes/ testes automaticos

Regra: modificacao nova entra na pasta do assunto e e ligada no codigo principal, sem mudar o comportamento do jogo.

Regra do Maycon (2026-12-26): toda modificacao pedida no jogo e editada dentro da pasta do assunto e ligada no codigo principal.
