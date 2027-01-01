// Temporada mensal da Corrida + Elo do Duelo (pastas ranking/ e duelo-online/)
// Temporada de verdade (2027-01-01, decisão do Maycon): o placar da Corrida
// zera todo mês no fuso America/Sao_Paulo, o mês anterior fica arquivado no
// servidor com o campeão, e o recorde histórico (títulos e troca de nick)
// fica separado, sem apagar conquistas. Sem prêmio automático prometido.
window.LP_TEMPORADA={
  // chave da temporada atual: 'YYYY-MM' no fuso America/Sao_Paulo
  mesKey:(d)=>new Intl.DateTimeFormat('en-CA',{timeZone:'America/Sao_Paulo',year:'numeric',month:'2-digit'}).format(d||new Date()),
  nome:(d)=>'Temporada '+(d||new Date()).toLocaleDateString('pt-BR',{timeZone:'America/Sao_Paulo',month:'long',year:'numeric'}),
  nomeDe:(chave)=>{const[y,m]=String(chave||'').split('-').map(Number);if(!y||!m)return'Temporada anterior';return'Temporada '+new Date(Date.UTC(y,m-1,15)).toLocaleDateString('pt-BR',{timeZone:'UTC',month:'long',year:'numeric'})},
  aviso:'Placar zera todo mês · mês anterior fica arquivado com o campeão · recorde histórico vale título'
};
window.LP_ELO=score=>score>=70000?'💎 Diamante':score>=45000?'🥇 Ouro':score>=30000?'🥈 Prata':score>=18000?'🥉 Bronze':'🐣 Iniciante';
