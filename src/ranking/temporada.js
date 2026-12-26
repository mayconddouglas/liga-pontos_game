// Temporada da Corrida + Elo do Duelo (pastas ranking/ e duelo-online/)
window.LP_TEMPORADA={nome:()=>{const d=new Date();return 'Temporada '+d.toLocaleDateString('pt-BR',{month:'long',year:'numeric'})},
premios:'🥇 1000●  🥈 500●  🥉 250● no fim do mês'};
window.LP_ELO=score=>score>=70000?'💎 Diamante':score>=45000?'🥇 Ouro':score>=30000?'🥈 Prata':score>=18000?'🥉 Bronze':'🐣 Iniciante';
