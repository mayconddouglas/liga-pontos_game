# Liga Pontos

Puzzle arcade retrô para jogar no navegador: **ligue os pontos da mesma cor, sem cruzar as linhas, e preencha todas as casas.**

▶ **Jogar agora:** https://ligapontos.vercel.app/

## Como joga

Arraste de um ponto colorido até o ponto da mesma cor, desenhando um caminho pelas casas do tabuleiro. Os caminhos não podem se cruzar e, para vencer, todas as casas precisam estar preenchidas. As três primeiras fases não têm relógio, para aprender sem pressa.

## Modos

- **Campanha** — mundos com temas próprios, fases chefe a cada 10 fases, estrelas, moedas e mapa de progresso.
- **Fase do Dia** — um tabuleiro novo por dia, com sequência (streak) para manter.
- **Corrida pelo Ranking** — 60 segundos para vencer o máximo de fases e subir no ranking online.
- **Duelo justo** — dois jogadores no mesmo aparelho. Cada um recebe um tabuleiro **diferente**, com a mesma dificuldade, então ninguém copia a solução do outro. O tempo do primeiro fica lacrado, jogadas extras e desfazer somam penalidade, e quem começa alterna a cada revanche. Também dá para duelar **online, cada um no seu celular**: crie um desafio, mande o link/código e joguem quando quiserem, com placar e revanche na mesma sala.
- **Loja e Memory Card** — itens de ajuda, cosméticos (paletas, blocos e trilhas) e slots de progresso com código de transferência.

Também tem conquistas, música lofi sintetizada no navegador, efeitos sonoros, vibração e modo daltônico com símbolos.

## Conta e progresso

Sem login, o progresso fica salvo no aparelho. Com **login Google**, o progresso sincroniza na nuvem (Supabase) e os rankings online ficam disponíveis. Veja a [política de privacidade](https://ligapontos.vercel.app/privacidade.html).

## Rodando localmente

Requer [Bun](https://bun.sh) (ou Node com npm).

```bash
bun install
bun run dev
```

Para o login Google e os rankings funcionarem localmente, copie `.env.example` para `.env` e preencha as variáveis públicas do Supabase. Sem elas, o jogo roda normalmente com progresso local.

```bash
bun run build   # build de produção (Vite)
```

## Estrutura

- `index.html` — o jogo inteiro: tabuleiro, modos, telas e sons.
- `src/supabase-cloud.ts` — login Google, save na nuvem e rankings via Supabase.
- `supabase/schema.sql` — tabelas e políticas de segurança (RLS) do banco.
- `public/` — imagem de compartilhamento, ícones e página de privacidade.

Deploy na [Vercel](https://vercel.com), com as variáveis `VITE_SUPABASE_URL` e `VITE_SUPABASE_PUBLISHABLE_KEY` configuradas no projeto.

---

**Liga Pontos v1.0.1.1 (beta)** — um jogo da **Brazeo.AI**, desenvolvido por Maycon Douglas.
© 2026 Brazeo.AI. Todos os direitos reservados.
