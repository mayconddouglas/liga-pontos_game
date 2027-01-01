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
// temporada mensal da Corrida (2027-01-01)
const temp=readFileSync(new URL('../ranking/temporada.js',import.meta.url),'utf8');
const tempPub=readFileSync(new URL('../../public/ranking/temporada.js',import.meta.url),'utf8');
const schema=readFileSync(new URL('../../supabase/schema.sql',import.meta.url),'utf8');
const cloud=readFileSync(new URL('../supabase-cloud.ts',import.meta.url),'utf8');
t('temporada sem promessa de premio',!/premio|1000●/.test(temp));
t('temporada fuso Sao Paulo',/America\/Sao_Paulo/.test(temp));
t('temporada src igual public',temp===tempPub);
t('arquivo dezembro no schema',/rush_season_scores/.test(schema)&&/'2026-12'/.test(schema));
t('virada mensal idempotente',/rush_ensure_seasons/.test(schema)&&/archived_at is null/.test(schema));
t('ranking le temporada atual',/season = cur/.test(schema));
t('recorde historico separado',/hist_score/.test(schema)&&/histScore/.test(cloud));
t('publicar corrida do mes',/rush_publish/.test(cloud)&&/p_season/.test(cloud));
t('republicar recorde nao polui mes',/\{season:false\}/.test(html));
console.log(`\n${ok} passaram, ${fail} falharam`);
process.exit(fail?1:0);
