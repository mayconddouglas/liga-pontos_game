// Temporada da Corrida + Elo do Duelo (pastas ranking/ e duelo-online/)
window.LP_TEMPORADA={nome:()=>{const d=new Date();return 'Temporada '+d.toLocaleDateString('pt-BR',{month:'long',year:'numeric'})},
premios:'🥇 1000●  🥈 500●  🥉 250● no fim do mês'};
window.LP_ELO=score=>score>=70000?'💎 Diamante':score>=45000?'🥇 Ouro':score>=30000?'🥈 Prata':score>=18000?'🥉 Bronze':'🐣 Iniciante';
// Recorde do mes separado do historico + premios
window.LP_TEMPORADA.mesKey=()=>{const d=new Date();return d.getFullYear()+'-'+(d.getMonth()+1)};
window.LP_TEMPORADA.premioDe=pos=>pos===1?1000:pos===2?500:pos===3?250:0;
