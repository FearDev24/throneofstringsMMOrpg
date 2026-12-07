# Strings — MMORPG top-down

> **Projeto autoral desenvolvido com Vibe Coding.** Há um demonstrador online em
> **[stringsmmo.duckdns.org](https://stringsmmo.duckdns.org/)**, uma [wiki pública](https://github.com/FearDev24/throneofstringsMMOrpg/wiki)
> e um [histórico de atualizações](CHANGELOG.md). O projeto tem distribuição-alvo para Android e
> Windows. A arquitetura é cliente-servidor com servidor autoritativo: o cliente envia intenções e
> o servidor controla validação, combate, loot, grupo e persistência. O desenvolvimento é assistido
> por Claude Code, OpenAI Codex e ChatGPT.

Vertical slice de um MMORPG mobile em Godot 4.7/GDScript: combate por alvo, caça contínua, habilidades por uso, treino offline, stamina, grupos com experiência compartilhada, analisador de caça e servidor autoritativo.

## Iniciar e testar

Requer Godot 4.7.1. No PowerShell:

```powershell
.\tools\run_server.ps1
.\tools\run_tests.ps1
.\tools\run_integration.ps1
```

Resultado reproduzido no workspace em 07/12/2026: 367 testes e 28.344 verificações; 360 casos passaram. Os 7 casos restantes pertencem ao harness de robustez ENet em processo único, que não saiu de `CONNECTING` no runtime disponível. A integração em dois processos também foi tentada, mas não estabeleceu uma sessão estável neste ambiente de execução. Não tratar esses números como validação de dispositivo, carga, produção ou servidor publicado.

A execução controlada registrada na auditoria anterior teve **367 testes, 28.353 verificações e 0 falhas**, além de **64 verificações de integração com servidor e dois clientes**, também sem falhas. A diferença entre as execuções está documentada em `docs/AI_DEVELOPMENT.md`; ambas são evidências locais, não testes de produção. O encerramento anterior registrou 13 objetos ObjectDB e 3 recursos em uso, que continuam como pendência de limpeza.

## Desenvolvimento assistido por IA — Vibe Coding

O fluxo transforma a especificação em fatias pequenas e verificáveis: modelar a ação como intenção de rede, validar no servidor, refletir o estado no cliente, testar protocolo/integração e registrar limitações. A evidência e as decisões estão em `docs/AI_DEVELOPMENT.md`; o backlog proposto está em `docs/AI_FEATURE_BACKLOG.md`.
