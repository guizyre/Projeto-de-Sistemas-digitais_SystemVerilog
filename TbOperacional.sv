// Testbench sequencial do módulo operacional cobrindo os cenários principais e bordas

`timescale 1us / 1ns

import fechadura_pkg::*;

module tb_operacional;

    logic        clk;
    logic        rst;
    logic        sensor_contato;
    logic        botao_interno;
    logic        botao_bloqueio;
    logic        botao_config;
    setupPac_t   data_setup_new;
    logic        data_setup_ok;
    digitosPac_t digitos_value;
    logic        digitos_valid;
    bcdPac_t     bcd_pac;
    logic        teclado_en;
    logic        display_en;
    logic        setup_on;
    logic        tranca;
    logic        bip;

    int erros     = 0;
    int testes_ok = 0;

    operacional dut (
        .clk            (clk),
        .rst            (rst),
        .sensor_contato (sensor_contato),
        .botao_interno  (botao_interno),
        .botao_bloqueio (botao_bloqueio),
        .botao_config   (botao_config),
        .data_setup_new (data_setup_new),
        .data_setup_ok  (data_setup_ok),
        .digitos_value  (digitos_value),
        .digitos_valid  (digitos_valid),
        .bcd_pac        (bcd_pac),
        .teclado_en     (teclado_en),
        .display_en     (display_en),
        .setup_on       (setup_on),
        .tranca         (tranca),
        .bip            (bip)
    );

    // Clock de 1 kHz, período de 1000 us
    initial begin
        clk = 1'b0;
        forever #500 clk = ~clk;
    end

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(1, tb_operacional);
        $dumpvars(0, tb_operacional.dut.ESTADO);
    end

    // Avança N ciclos e espera 1 us após a borda de subida para ler saídas estáveis
    task automatic esperar_ciclos(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    task automatic verificar(input string nome_teste, input logic condicao);
        if (condicao) begin
            $display("[OK]   %s", nome_teste);
            testes_ok++;
        end else begin
            $display("[ERRO] %s | EST=%0d | tranca=%b | tec_en=%b | disp_en=%b | setup_on=%b | bip=%b | bcd=%h",
                     nome_teste, dut.ESTADO, tranca, teclado_en, display_en, setup_on, bip, bcd_pac);
            erros++;
        end
    endtask

    // 103 ciclos cobrem 2 FFs de sincronização, 100 do debounce e 1 ciclo da FSM
    task automatic acionar_botao_interno();
        botao_interno = 1'b1;
        esperar_ciclos(103);
        botao_interno = 1'b0;
    endtask

    task automatic acionar_botao_config();
        botao_config = 1'b1;
        esperar_ciclos(103);
        botao_config = 1'b0;
    endtask

    task automatic mudar_porta(input logic fechada);
        sensor_contato = fechada;
        esperar_ciclos(103);
    endtask

    task automatic enviar_perfil(input logic [3:0] n);
        digitos_value = {{18{4'hF}}, 4'hA, n};
        digitos_valid = 1'b1;
        esperar_ciclos(1);
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    task automatic enviar_asterisco(input logic [79:0] padrao_barramento);
        digitos_value = padrao_barramento;
        digitos_valid = 1'b0;
        esperar_ciclos(1);

        digitos_value = padrao_barramento;
        digitos_valid = 1'b1;
        esperar_ciclos(1);

        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    task automatic enviar_hash();
        digitos_value = {{18{4'hF}}, 8'hAB};
        digitos_valid = 1'b1;
        esperar_ciclos(1);
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    task automatic enviar_timeout();
        digitos_value = {20{4'hE}};
        digitos_valid = 1'b1;
        esperar_ciclos(1);
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    task automatic tentar_login(input logic [3:0] perfil, input logic [79:0] padrao_senha);
        enviar_perfil(perfil);
        esperar_ciclos(2);
        enviar_asterisco(padrao_senha);
    endtask

    initial begin
        $display("=========================================================================");
        $display(" INICIANDO TESTBENCH DO MODULO OPERACIONAL - FECHADURA ELETRONICA V2 ");
        $display("=========================================================================");

        rst            = 1'b0;
        sensor_contato = 1'b1; // 1 = porta fechada
        botao_interno  = 1'b0;
        botao_bloqueio = 1'b0;
        botao_config   = 1'b0;
        data_setup_new = SETUP_DEFAULT;
        data_setup_ok  = 1'b0;
        digitos_value  = {20{4'hF}};
        digitos_valid  = 1'b0;
        esperar_ciclos(5);

        $display("\n--- [T1] Estado Inicial, Debounce (100 ciclos) e Botao Interno ---");
        verificar("T1.1 - Ao energizar: tranca=1, teclado_en=1, display_en=1, setup_on=0, bip=0, display apagado",
                  (tranca == 1'b1 && teclado_en == 1'b1 && display_en == 1'b1 &&
                   setup_on == 1'b0 && bip == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        // Pulso curto de 80 ciclos para confirmar que o debounce rejeita ruído
        botao_interno = 1'b1;
        esperar_ciclos(80);
        botao_interno = 1'b0;
        esperar_ciclos(30);
        verificar("T1.2 - Debounce rejeita pulso de 80 ciclos (< 100) no botao_interno (tranca continua 1)",
                  (tranca == 1'b1 && bip == 1'b0));

        acionar_botao_interno();
        verificar("T1.3 - Botao interno confirmado: abre tranca (0) e inicia 1 bip curto (bip=1)",
                  (tranca == 1'b0 && bip == 1'b1 && bcd_pac == {6{COD_APAGA}}));

        esperar_ciclos(99);
        verificar("T1.4 - Bip curto permanece em 1 no 100o ciclo", (bip == 1'b1));
        esperar_ciclos(1);
        verificar("T1.5 - Bip curto desliga exatamente apos 100 ciclos (bip=0)", (bip == 1'b0));

        esperar_ciclos(10);
        acionar_botao_interno();
        verificar("T1.6 - Botao interno com tranca aberta e porta fechada: fecha tranca (1) sem bip",
                  (tranca == 1'b1 && bip == 1'b0));
        esperar_ciclos(110); // espera soltar no debounce

        $display("\n--- [T2] Login por Perfil (A+n), Janela de 5s, '#', Timeout e Travamento Automatico ---");

        enviar_asterisco({{16{4'hF}}, 16'h1234});
        verificar("T2.1 - Pulso de '*' sem A+n antes e ignorado (sem erro e sem bip)",
                  (tranca == 1'b1 && bip == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        enviar_perfil(4'd0);
        esperar_ciclos(10);
        enviar_hash();
        enviar_asterisco({{16{4'hF}}, 16'h1234});
        verificar("T2.2 - Tecla '#' dentro da janela descarta o perfil em silencio",
                  (tranca == 1'b1 && bip == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        enviar_perfil(4'd0);
        esperar_ciclos(5000);
        enviar_asterisco({{16{4'hF}}, 16'h1234});
        verificar("T2.3 - Janela de 5000 ciclos expira sem '*' e descarta perfil em silencio",
                  (tranca == 1'b1 && bip == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        enviar_perfil(4'd0);
        esperar_ciclos(5);
        enviar_timeout();
        verificar("T2.4 - Timeout (20xE) com tranca fechada descarta perfil e inicia 1 bip longo (1000 ciclos)",
                  (tranca == 1'b1 && bip == 1'b1));
        esperar_ciclos(999);
        verificar("T2.5 - Bip longo continua ativo no 1000o ciclo", (bip == 1'b1));
        esperar_ciclos(1);
        verificar("T2.6 - Bip longo termina exatamente apos 1000 ciclos (bip=0)", (bip == 1'b0));

        // Testa dígitos extras antes e depois da senha 1234
        tentar_login(4'd0, {{13{4'hF}}, 28'h9812347});
        verificar("T2.7 - Login A+0 com digitos extras ('9812347*') abre tranca=0 e toca 1 bip curto",
                  (tranca == 1'b0 && bip == 1'b1));

        // A tranca abre na borda do pulso '*'; o travamento fecha exatamente 5000 ciclos depois
        esperar_ciclos(4999);
        verificar("T2.8 - No ciclo 4999 de tranca_aut_time (5s), tranca ainda esta aberta (0)",
                  (tranca == 1'b0));
        esperar_ciclos(1);
        verificar("T2.9 - No ciclo 5000 de tranca_aut_time (5s), tranca fecha sozinha (1)",
                  (tranca == 1'b1));

        $display("\n--- [T3] Cenario 3 (PDF): Entrada no Setup, Autenticacao e Recebimento de Parametros ---");

        tentar_login(4'd0, {{16{4'hF}}, 16'h1234});
        mudar_porta(1'b0);
        verificar("T3.1 - Porta aberta com tranca aberta: inicia contagem regressiva 05 em HEX1..0",
                  (tranca == 1'b0 && bcd_pac == 24'hFFFF05));

        acionar_botao_config();
        verificar("T3.2 - Passo 1 (Cenario 3): botao_config entra em AUTENTICACAO mantendo contagem no display",
                  (dut.ESTADO == dut.AUTENTICACAO && setup_on == 1'b0 && bcd_pac.BCD1 == 4'd0));

        tentar_login(4'd0, {{16{4'hF}}, 16'h9999});
        verificar("T3.3 - Passo 2 (Cenario 3): master errada na autenticacao desliga teclado_en=0 por 1s e toca 3 bips (sem mostrar tracos)",
                  (teclado_en == 1'b0 && bip == 1'b1 && bcd_pac.BCD5 == COD_APAGA));

        // Confere o padrão de 3 bips curtos: 100 ligado e 100 desligado
        esperar_ciclos(100);
        verificar("T3.4 - Padrao de 3 bips curtos: 1o intervalo desligado (ciclo 100..199)", (bip == 1'b0));
        esperar_ciclos(100);
        verificar("T3.5 - Padrao de 3 bips curtos: 2o bip ligado (ciclo 200..299)", (bip == 1'b1));
        esperar_ciclos(100);
        verificar("T3.6 - Padrao de 3 bips curtos: 2o intervalo desligado (ciclo 300..399)", (bip == 1'b0));
        esperar_ciclos(100);
        verificar("T3.7 - Padrao de 3 bips curtos: 3o bip ligado (ciclo 400..499)", (bip == 1'b1));
        esperar_ciclos(600);
        verificar("T3.8 - Apos 1000 ciclos, teclado_en volta a 1 e continua aguardando na AUTENTICACAO",
                  (teclado_en == 1'b1 && dut.ESTADO == dut.AUTENTICACAO));

        tentar_login(4'd0, {{16{4'hF}}, 16'h1234});
        verificar("T3.9 - Passo 3 (Cenario 3): master certa sobe setup_on=1, baixa display_en=0 e NAO gera bip",
                  (setup_on == 1'b1 && display_en == 1'b0 && bip == 1'b0 && tranca == 1'b0));

        // Simula a saída do Setup entregando usuários e recarga do visitante
        data_setup_new                   = SETUP_DEFAULT;
        data_setup_new.senha_usuario[1]  = 48'hFFFF_FFFF_1111;
        data_setup_new.senha_usuario[2]  = 48'hFFFF_FFFF_2222;
        data_setup_new.senha_usuario[3]  = 48'hFFFF_FFFF_1234;
        data_setup_new.senha_visitante   = 48'hFFFF_FFFF_4321;
        data_setup_new.visitante_usos    = 4'd2;
        data_setup_new.visitante_recarga = 1'b1;
        data_setup_ok                    = 1'b1;
        esperar_ciclos(1);
        data_setup_ok                    = 1'b0;
        verificar("T3.10 - Passo 4 (Cenario 3): com data_setup_ok=1, Operacional copia parametros, baixa setup_on=0 e reinicia contagem 05",
                  (setup_on == 1'b0 && display_en == 1'b1 && bcd_pac == 24'hFFFF05));

        mudar_porta(1'b1);
        acionar_botao_interno();
        esperar_ciclos(110);

        $display("\n--- [T4] Cenario 1 (PDF): Usuario Erra 2 Vezes, Acerta, Porta Abre e Toca Bip Continuo ---");

        tentar_login(4'd3, {{16{4'hF}}, 16'h5555});
        verificar("T4.1 - Passo 1 (Cenario 1): 1o erro gera 3 bips curtos, HEX0='-' (FFFFFA) e teclado_en=0",
                  (tranca == 1'b1 && teclado_en == 1'b0 && bip == 1'b1 && bcd_pac == 24'hFFFFFA));
        esperar_ciclos(1000);
        verificar("T4.2 - Apos 1000 ciclos, teclado_en volta a 1 mantendo 1 traco no display (FFFFFA)",
                  (teclado_en == 1'b1 && bcd_pac == 24'hFFFFFA));

        tentar_login(4'd3, {{16{4'hF}}, 16'h6666});
        verificar("T4.3 - Passo 2 (Cenario 1): 2o erro mostra 2 tracos em HEX1..0 (FFFFAA) e teclado_en=0",
                  (tranca == 1'b1 && teclado_en == 1'b0 && bip == 1'b1 && bcd_pac == 24'hFFFFAA));
        esperar_ciclos(1000);

        tentar_login(4'd3, {{16{4'hF}}, 16'h1234});
        verificar("T4.4 - Passo 3 (Cenario 1): A+3 acerta ('1234*'), abre tranca=0, 1 bip curto e apaga tracos",
                  (tranca == 1'b0 && bip == 1'b1 && bcd_pac == {6{COD_APAGA}}));

        mudar_porta(1'b0);
        verificar("T4.5 - Passo 4 (Cenario 1): porta abre e mostra 05 em HEX1..0", (bcd_pac == 24'hFFFF05 && bip == 1'b0));
        esperar_ciclos(1000);
        verificar("T4.6 - Contagem de porta aberta: mostra 04", (bcd_pac == 24'hFFFF04));
        esperar_ciclos(1000);
        verificar("T4.7 - Contagem de porta aberta: mostra 03", (bcd_pac == 24'hFFFF03));
        esperar_ciclos(1000);
        verificar("T4.8 - Contagem de porta aberta: mostra 02", (bcd_pac == 24'hFFFF02));
        esperar_ciclos(1000);
        verificar("T4.9 - Contagem de porta aberta: mostra 01", (bcd_pac == 24'hFFFF01 && bip == 1'b0));
        esperar_ciclos(1000);
        verificar("T4.10 - Fim de bip_time: mostra 00 em HEX1..0 e aciona bip continuo (bip=1)",
                  (bcd_pac == 24'hFFFF00 && bip == 1'b1));

        mudar_porta(1'b1);
        verificar("T4.11 - Passo 5 (Cenario 1): porta fecha -> bip desliga na hora e display apaga",
                  (bip == 1'b0 && bcd_pac == {6{COD_APAGA}} && tranca == 1'b0));
        esperar_ciclos(5000);
        verificar("T4.12 - Apos tranca_aut_time (5000 ciclos), tranca fecha (tranca=1)",
                  (tranca == 1'b1));

        $display("\n--- [T5] Cenario 2 (PDF): Visitante (A+9) com 2 Usos, Esgotamento e Recarga ---");

        tentar_login(4'd9, {{16{4'hF}}, 16'h4321});
        verificar("T5.1 - Passo 2 (Cenario 2): 1o uso do visitante (A+9) abre a tranca (restam 1 uso)",
                  (tranca == 1'b0 && bip == 1'b1));
        acionar_botao_interno();
        esperar_ciclos(110);

        tentar_login(4'd9, {{16{4'hF}}, 16'h4321});
        verificar("T5.2 - Passo 4 (Cenario 2): 2o uso do visitante (A+9) abre a tranca (restam 0 usos)",
                  (tranca == 1'b0 && bip == 1'b1));
        acionar_botao_interno();
        esperar_ciclos(110);

        tentar_login(4'd9, {{16{4'hF}}, 16'h4321});
        verificar("T5.3 - Passo 5 (Cenario 2): com usos=0, A+9 e ignorado (nao abre, sem bip e sem erro)",
                  (tranca == 1'b1 && bip == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        $display("\n--- [T6] Cenario 5 (PDF): Bloqueio Progressivo (5s->10s->20s) e Liberacao ---");

        for (int i = 1; i <= 4; i++) begin
            tentar_login(4'd1, {{16{4'hF}}, 16'h9999});
            esperar_ciclos(1000);
        end
        verificar("T6.1 - Apos 4 erros de A+1, display mostra 4 tracos (FFAAAA)",
                  (bcd_pac == 24'hFFAAAA && teclado_en == 1'b1));

        tentar_login(4'd1, {{16{4'hF}}, 16'h9999});
        verificar("T6.2 - Passo 1 (Cenario 5): 5o erro inicia BLOQUEIO de 5000 ciclos (teclado_en=0, 6 tracos fixos AAAAAA)",
                  (teclado_en == 1'b0 && bcd_pac == 24'hAAAAAA));

        esperar_ciclos(5000);
        verificar("T6.3 - Passo 2 (Cenario 5): fim do bloqueio de 5s -> entra em LIBERACAO (teclado_en=1, pisca comeca aceso AAAAAA)",
                  (teclado_en == 1'b1 && bcd_pac == 24'hAAAAAA));

        esperar_ciclos(500);
        verificar("T6.4 - Pisca na Liberacao: apos 500 ciclos alterna para apagado (FFFFFF)",
                  (bcd_pac == 24'hFFFFFF));
        esperar_ciclos(500);
        verificar("T6.5 - Pisca na Liberacao: apos 1000 ciclos volta para aceso (AAAAAA)",
                  (bcd_pac == 24'hAAAAAA));

        tentar_login(4'd1, {{16{4'hF}}, 16'h9999});
        verificar("T6.6 - Passo 3 (Cenario 5): erro na Liberacao inicia BLOQUEIO nivel 2 (10000 ciclos)",
                  (teclado_en == 1'b0 && bcd_pac == 24'hAAAAAA));
        esperar_ciclos(9999);
        verificar("T6.7 - No ciclo 9999 do Bloqueio nivel 2, ainda esta bloqueado", (teclado_en == 1'b0));
        esperar_ciclos(1);
        verificar("T6.8 - No ciclo 10000, entra em LIBERACAO novamente", (teclado_en == 1'b1));

        tentar_login(4'd1, {{16{4'hF}}, 16'h9999});
        verificar("T6.9 - Passo 4 (Cenario 5): erro na Liberacao inicia BLOQUEIO nivel 3 (20000 ciclos)",
                  (teclado_en == 1'b0 && bcd_pac == 24'hAAAAAA));
        esperar_ciclos(20000);
        verificar("T6.10 - Fim dos 20000 ciclos do Bloqueio nivel 3 -> entra em LIBERACAO", (teclado_en == 1'b1));

        tentar_login(4'd2, {{16{4'hF}}, 16'h9999});
        verificar("T6.11 - Passo 6 (Cenario 5): erro de A+2 entra no mesmo bloqueio de 20000 ciclos da fechadura",
                  (teclado_en == 1'b0 && bcd_pac == 24'hAAAAAA));
        esperar_ciclos(20000);

        esperar_ciclos(15000);
        verificar("T6.12 - Apos 15000 ciclos na Liberacao, o pisca dos tracos apaga (FFFFFF)",
                  (bcd_pac == 24'hFFFFFF && teclado_en == 1'b1));

        tentar_login(4'd2, {{16{4'hF}}, 16'h2222});
        verificar("T6.13 - Passo 7 (Cenario 5): A+2 acerta ('2222*'), abre tranca=0 e zera erros e nivel",
                  (tranca == 1'b0 && bip == 1'b1 && bcd_pac == {6{COD_APAGA}}));

        esperar_ciclos(5010); // espera fechar automático
        tentar_login(4'd1, {{16{4'hF}}, 16'h9999});
        verificar("T6.14 - Passo 8 (Cenario 5): apos abrir a tranca, as 5 tentativas voltaram (erro mostra 1 traco FFFFFA)",
                  (tranca == 1'b1 && bcd_pac == 24'hFFFFFA));

        esperar_ciclos(60000);
        verificar("T6.15 - Apos 60000 ciclos sem nova tentativa, erros voltam a 0 e display apaga",
                  (bcd_pac == {6{COD_APAGA}}));

        $display("\n--- [T7] Modo Nao Perturbe (botao_bloqueio por 3000 ciclos em Repouso Puro) ---");

        // 102 ciclos de sync e debounce + 3000 ciclos segurando o botão
        botao_bloqueio = 1'b1;
        esperar_ciclos(102 + 2999);
        verificar("T7.1 - Com 2999 ciclos confirmados de botao_bloqueio, Nao Perturbe ainda nao ativou",
                  (dut.nao_perturbe == 1'b0));
        esperar_ciclos(1);
        verificar("T7.2 - No 3000o ciclo confirmado de botao_bloqueio (sem precisar soltar), Nao Perturbe ativa!",
                  (dut.nao_perturbe == 1'b1 && dut.ESTADO == dut.NAO_PERTURBE));
        botao_bloqueio = 1'b0;
        esperar_ciclos(110);

        tentar_login(4'd1, {{16{4'hF}}, 16'h1111});
        verificar("T7.3 - No Nao Perturbe, perfil A+1 e ignorado (nao abre, sem bip e sem erro)",
                  (tranca == 1'b1 && bip == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        tentar_login(4'd0, {{16{4'hF}}, 16'h1234});
        verificar("T7.4 - A+0 + senha master abre a tranca=0, toca 1 bip curto e desativa o Nao Perturbe",
                  (tranca == 1'b0 && bip == 1'b1 && dut.nao_perturbe == 1'b0));
        acionar_botao_interno();
        esperar_ciclos(110);

        $display("\n--- [T8] Cenario 4 (PDF) e Secao 3.11: Reset de Estados, Parcial, Total e Porta no Reset ---");

        tentar_login(4'd0, {{16{4'hF}}, 16'h1234});
        mudar_porta(1'b0);
        rst = 1'b1;
        esperar_ciclos(500);
        verificar("T8.1a - Enquanto rst=1 com tranca aberta: tranca mantem 0, bip=0, teclado_en=1 e display apagado",
                  (tranca == 1'b0 && bip == 1'b0 && teclado_en == 1'b1 && bcd_pac == {6{COD_APAGA}}));
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T8.1b - Ao soltar rst (<5000 ciclos) com porta e tranca abertas: entra direto em PORTA_ABERTA (05)",
                  (tranca == 1'b0 && bcd_pac == 24'hFFFF05));

        mudar_porta(1'b1);
        rst = 1'b1;
        esperar_ciclos(500);
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T8.2 - Ao soltar rst com porta fechada e tranca destravada: aciona tranca=1 e vai para REPOUSO",
                  (tranca == 1'b1 && dut.ESTADO == dut.REPOUSO));

        rst = 1'b1;
        esperar_ciclos(7000);
        rst = 1'b0;
        esperar_ciclos(1);
        tentar_login(4'd3, {{16{4'hF}}, 16'h1234});
        verificar("T8.3a - Passo 3 (Cenario 4): apos Reset Parcial (7000 ciclos), usuario 3 nao esta mais cadastrado (gera erro)",
                  (tranca == 1'b1 && bip == 1'b1 && bcd_pac == 24'hFFFFFA));
        esperar_ciclos(1000);

        tentar_login(4'd0, {{16{4'hF}}, 16'h1234});
        verificar("T8.3b - Passo 4 (Cenario 4): senha master foi preservada no Reset Parcial e abre a tranca",
                  (tranca == 1'b0 && bip == 1'b1));
        acionar_botao_interno();
        esperar_ciclos(110);

        rst = 1'b1;
        esperar_ciclos(10005);
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T8.4 - Reset Total (>= 10000 ciclos): restaura padrao de fabrica em REPOUSO",
                  (tranca == 1'b1 && dut.params_op == SETUP_DEFAULT && dut.nao_perturbe == 1'b0));

        $display("\n--- [T9] Casos de Borda Extras: cont_desbloqueio (60s), Visitante na Liberacao e Cancelamento da Autenticacao ---");

        for (int i = 1; i <= 4; i++) begin
            tentar_login(4'd0, {{16{4'hF}}, 16'h9999});
            esperar_ciclos(1000);
        end
        tentar_login(4'd0, {{16{4'hF}}, 16'h9999});
        esperar_ciclos(5000);
        esperar_ciclos(15000);
        verificar("T9.1a - Na Liberacao apos 15000 ciclos, pisca esta apagado (FFFFFF)",
                  (dut.ESTADO == dut.LIBERACAO && bcd_pac == 24'hFFFFFF));

        // Visitante zerado na liberação reativa o pisca pelo toque mas não gasta a tentativa
        tentar_login(4'd9, {{16{4'hF}}, 16'h4321});
        verificar("T9.1b - Visitante com usos=0 na Liberacao: nao gasta tentativa (continua em LIBERACAO) e reinicia pisca aceso (AAAAAA)",
                  (dut.ESTADO == dut.LIBERACAO && teclado_en == 1'b1 && bcd_pac == 24'hAAAAAA));

        esperar_ciclos(59999);
        verificar("T9.2a - Apos 59.999 ciclos sem toque na Liberacao, ainda permanece em LIBERACAO",
                  (dut.ESTADO == dut.LIBERACAO));
        esperar_ciclos(1);
        verificar("T9.2b - No 60.000o ciclo sem toque (cont_desbloqueio), zera erros/nivel e volta ao REPOUSO com tranca=1",
                  (dut.ESTADO == dut.REPOUSO && dut.erros == 3'd0 && dut.nivel_bloqueio == 2'd0 && tranca == 1'b1));

        tentar_login(4'd0, {{16{4'hF}}, 16'h1234});
        mudar_porta(1'b0);
        acionar_botao_config();
        verificar("T9.3a - Entrou em AUTENTICACAO com porta e tranca abertas",
                  (dut.ESTADO == dut.AUTENTICACAO));

        enviar_hash();
        verificar("T9.3b - Tecla '#' cancela AUTENTICACAO e retorna a PORTA_ABERTA mantendo contagem do bip",
                  (dut.ESTADO == dut.PORTA_ABERTA && bcd_pac == 24'hFFFF05));

        esperar_ciclos(110);
        acionar_botao_config();
        mudar_porta(1'b1);
        verificar("T9.3c - Fechar a porta durante AUTENTICACAO cancela autenticacao e inicia TRANCA_ABERTA",
                  (dut.ESTADO == dut.TRANCA_ABERTA && bcd_pac == {6{COD_APAGA}}));

        $display("\n=========================================================================");
        $display(" FIM DA SIMULACAO | Sucessos: %0d | Falhas: %0d", testes_ok, erros);
        if (erros == 0)
            $display(" RESULTADO: MODULO OPERACIONAL 100%% APROVADO EM TODOS OS TESTES!");
        else
            $display(" RESULTADO: ENCONTRADAS %0d FALHAS. VERIFIQUE O LOG ACIMA.", erros);
        $display("=========================================================================");
        $finish;
    end

endmodule
