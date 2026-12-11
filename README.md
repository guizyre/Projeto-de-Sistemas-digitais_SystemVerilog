# Projeto de Sistemas Digitais — Fechadura Eletrônica v2 (SystemVerilog)

Implementação em **SystemVerilog** do projeto **Fechadura Eletrônica v2** para a disciplina **PSD (2026.2)**, desenvolvido para síntese em FPGA (**DE1-SoC / Quartus Prime**) e simulação funcional.

## Estrutura do Repositório

### Código-fonte dos módulos
- `fechadura_pkg.sv` — Pacote compartilhado com tipos (`digitosPac_t`, `senhaPac_t`, `setupPac_t`, `bcdPac_t`) e constantes (`SETUP_DEFAULT`, `SENHA_VAZIA`, códigos BCD).
- `decodificador_de_tecladoGK.sv` — Módulo `decodificador_de_teclado`: varredura de teclado matricial 4x4, sincronizador, debounce (pressionar e soltar), auto-repetição, combinações `A + n`, teclas especiais e timeout.
- `Setup.sv` — Módulo `setup`: máquina de estados dos menus `00` a `15`, configuração de bip, tempos, senhas (master, usuários 1–8 e visitante), inatividade de 60 s e handshake de saída.
- `Operacional.sv` — Módulo `operacional`: controle de login por perfil, travamento automático, alerta de porta aberta, bloqueio progressivo, modo Não Perturbe, bips codificados, entrada no Setup e reset por duração.
- `Display.sv` — Módulo `display`: multiplexação entre Operacional e Setup e decodificação BCD para displays de 7 segmentos ativos em zero.
- `FechaduraFinal.sv` — Arquivo único consolidado para síntese/entrega com o módulo topo oficial `fechadura`, divisor de clock (50 MHz → 1 kHz), sincronizadores de 2 flip-flops + debounce de 100 ciclos (`rst`, `sensor_contato`, `botao_interno`, `botao_bloqueio`, `botao_config`) e todos os submódulos integrados.

### Testbenches
- `TbTeclado.sv` — Testbench sequencial do módulo `decodificador_de_teclado`.
- `TbSetup.sv` — Testbench do módulo `setup`.
- `TbOperacional.sv` — Testbench do módulo `operacional`.
- `TbDisplay.sv` — Testbench do módulo `display`.
- `TbFechadura.sv` — Testbench integrado caixa-preta do sistema completo (`fechadura`).

### Projetos Quartus e Documentação
- `projeto_placa/` — Arquivos de mapeamento e testes na placa DE1-SoC (`DE1_SOC_golden_top.sv`, `modulo_extra.sv`, `.qpf`, `.qsf`).
- `quartus_setup/` — Projeto Quartus do módulo Setup (`.qpf`, `.qsf`).
- `Documentacao_Setup.pdf` — Documentação entregue do módulo Setup.
- `Modulo_Teclado_PSD-2026_2_revisado_v2.pdf` — Especificação do módulo Teclado.
- `Fechadura_V2_Operacional_Setup_Display_20262.pdf` — Especificação dos módulos Operacional, Setup e Display.
