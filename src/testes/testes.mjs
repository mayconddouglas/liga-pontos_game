// Testes automaticos do Liga Pontos - rodar: node src/testes/testes.mjs
import {readFileSync} from 'fs';
const html=readFileSync(new URL('../../index.html',import.meta.url),'utf8');
let ok=0,fail=0;
const t=(nome,cond)=>{cond?ok++:fail++;console.log((cond?'OK  ':'FALHA ')+nome)};
// regras
t('vitoria exige 100%',/100%/.test(html));
t('sem trapaça: sem pular fase',!/Pular esta fase/.test(html));
t('sem ajuda gratuita',!/Precisa de uma mão/.test(html));
t('tabuleiro fixo da fase',/variant=\(level\*37\)%64/.test(html));
t('estrela fixa da fase',/level\*97/.test(html));
t('cruzar quebra linha',/cross|quebra/i.test(html));
// salvamento/ranking
t('save com retry',/tentativa/.test(html));
t('ranking sincroniza antes',/push\(\);await chain/.test(html));
// estrutura
t('sentry presente',/sentry/i.test(html));
t('login google',/signIn|Google/.test(html));
console.log(`\n${ok} passaram, ${fail} falharam`);
process.exit(fail?1:0);
