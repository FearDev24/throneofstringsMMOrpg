# Strings — MMORPG top-down

Vertical slice de um MMORPG mobile em Godot 4.7/GDScript, com combate por alvo, caça contínua, habilidades por uso, bonecos de treino, treino offline, stamina, grupos com experiência compartilhada, analisador de caça e servidor autoritativo.

## Iniciar e testar

Requer Godot 4.7.1 e Android SDK/JDK para exportação Android. No PowerShell:

    .\tools\run_server.ps1
    .\tools\run_tests.ps1
    .\tools\run_integration.ps1

Auditoria de 07/12/2026: 367 testes, 28.353 verificações e 0 falhas; a integração real com servidor e dois clientes teve 64 verificações e 0 falhas. O encerramento ainda registrou 13 objetos ObjectDB e 3 recursos em uso, pendência de limpeza.

## Desenvolvimento assistido por IA

O fluxo é específico para a fronteira de servidor autoritativo: modelar a ação como intenção de rede, validar no servidor, refletir o estado no cliente, executar testes de protocolo e integração e registrar limitações. Não há alegação de servidor publicado, capacidade de carga ou validação em dispositivo.
