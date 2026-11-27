---
name: exercicios-vocais
description: Criar, rever e manter os exercícios e rotinas do Painel de Exercícios Vocais do Transpone (JSON de conteúdo + vídeos do YouTube com timestamp verificado pelo /watch). Usar quando pedirem para adicionar/editar um exercício vocal, criar uma rotina, ou rever/atualizar os vídeos e minutos do painel vocal.
---

# Exercícios vocais — Painel do Transpone

## O que este painel é
Exercícios gerais de técnica vocal para cantores de todos os níveis (incluindo músicos de igreja e bandas). Não é terapia: nunca prometas curar rouquidão ou problemas de voz.

## Princípios pedagógicos (seguir sempre)
1. Começar suave e na região média da voz; só depois alargar para o grave e o agudo.
2. Ordem de uma rotina: corpo/respiração → aquecimento suave (trato vocal semiocluído) → ressonância → extensão/passagem → agilidade/afinação → articulação → (depois de cantar) desaquecimento.
3. O aquecimento suave usa exercícios de trato vocal semiocluído (vibração de lábios e de língua, canudo, humming, consoantes sonoras como z/v, vogais arredondadas u/o). São os mais usados por professores e fonoaudiólogos porque deixam a voz vibrar com menos esforço.
4. Duração: um aquecimento de 5 a 10 minutos já ajuda a maioria das pessoas antes de cantar. Um aquecimento completo pode ir até 15–20 minutos.
5. Desaquecimento: glissandos descendentes suaves e voltar à voz de fala.
6. Volume moderado e nunca gritado. Subir de meio em meio tom e parar antes do desconforto.

## Segurança (incluir em todo o exercício, no campo pare_se)
- Parar se houver dor, ardor, picada, sensação de aperto ou se a voz ficar rouca.
- Rouquidão que não passa em algumas semanas, dor ao falar ou perda de voz: procurar médico otorrinolaringologista ou fonoaudiólogo.
- Hidratação e pausas de voz fazem parte da rotina.

## Formato de cada exercício
Seguir o schema de `vocal_exercises.json` (id kebab-case, categoria e nível como enums, passo_a_passo, padrao_melodico, erros_comuns, dicas, pare_se, variacoes, videos[], tags). Textos originais em PT-BR, frases curtas, segunda pessoa ("Relaxe os ombros…").

## Vídeos e "Ir para o vídeo"
- Guardar apenas youtube_id + inicio_seg (+ fim_seg). As URLs são geradas pelo código:
  - https://www.youtube.com/watch?v=ID&t=SEGs
  - https://youtu.be/ID?t=SEG
  - embed: ...?start=SEG&end=SEG (só segundos inteiros)
- NUNCA inventar timestamp. Verificar sempre com:
  1. /watch <url> --detail transcript (encontrar o início da demonstração)
  2. /watch <url> --start mm:ss --end mm:ss --detail balanced (confirmar visualmente se houver dúvida)
- inicio_seg fica 2–3 s antes da demonstração; fim_seg no fim dela.
- Marcar verificado: true e verificado_em: AAAA-MM-DD. Sem verificação → verificado: false e avisar o utilizador.
- Preferir vídeos em português; o utilizador aprova os vídeos/canais antes da análise.
- Não guardar transcrições, frames nem ficheiros de vídeo no repositório. A nota_curadoria é um resumo próprio de 1 linha.
- Depois de mexer em vídeos, atualizar docs/curadoria-videos-vocais.md (tabela com links clicáveis com tempo).

## Checklist antes de terminar qualquer alteração
- [ ] O JSON passa no teste do validador (IDs únicos, enums válidos, rotinas com somas certas, youtube_id com 11 caracteres).
- [ ] Todo o exercício tem pare_se.
- [ ] Todo o vídeo novo tem verificado_em de hoje.
- [ ] A rotina começa suave/região média e termina a descer.
- [ ] Testes e lint passam.
