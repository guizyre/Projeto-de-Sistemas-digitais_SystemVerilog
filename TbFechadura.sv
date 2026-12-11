`timescale 1ns / 1ps

module tb_fechadura;

    // Portas oficiais do módulo fechadura (teste caixa-preta)
    logic       clk            = 1'b0;
    logic       rst            = 1'b0;
    logic       sensor_contato = 1'b1; // 1 = porta fechada, 0 = porta aberta
    logic       botao_interno  = 1'b0;
    logic       botao_bloqueio = 1'b0;
    logic       botao_config   = 1'b0;
    logic [3:0] col_matriz;
    logic [3:0] lin_matriz;
    logic [6:0] dispHEX0, dispHEX1, dispHEX2, dispHEX3, dispHEX4, dispHEX5;
    logic       tranca;
    logic       bip;

    // Tabela oficial de 7 segmentos (ativo em 0)
    localparam logic [6:0] SEG_0     = 7'h40;
    localparam logic [6:0] SEG_1     = 7'h79;
    localparam logic [6:0] SEG_2     = 7'h24;
    localparam logic [6:0] SEG_3     = 7'h30;
    localparam logic [6:0] SEG_4     = 7'h19;
    localparam logic [6:0] SEG_5     = 7'h12;
    localparam logic [6:0] SEG_6     = 7'h02;
    localparam logic [6:0] SEG_7     = 7'h78;
    localparam logic [6:0] SEG_8     = 7'h00;
    localparam logic [6:0] SEG_9     = 7'h10;
    localparam logic [6:0] SEG_TRACO = 7'h3F; // "-"
    localparam logic [6:0] SEG_E     = 7'h06; // "E"
    localparam logic [6:0] SEG_OFF   = 7'h7F; // apagado

    int testes_ok = 0;
    int erros     = 0;

    // Emulador físico da matriz 4x4 (0 = tecla pressionada, 1 = pull-up)
    // Linha 1 (bit 3): 1, 2, 3, A
    // Linha 2 (bit 2): 4, 5, 6, B
    // Linha 3 (bit 1): 7, 8, 9, C
    // Linha 4 (bit 0): *, 0, #, D
    logic [3:0] tecla_row [0:3];

    always_comb begin
        col_matriz = 4'b1111;
        if (lin_matriz[3] == 1'b0) col_matriz &= tecla_row[0];
        if (lin_matriz[2] == 1'b0) col_matriz &= tecla_row[1];
        if (lin_matriz[1] == 1'b0) col_matriz &= tecla_row[2];
        if (lin_matriz[0] == 1'b0) col_matriz &= tecla_row[3];
    end

    fechadura dut (
        .clk            (clk),
        .rst            (rst),
        .sensor_contato (sensor_contato),
        .botao_interno  (botao_interno),
        .botao_bloqueio (botao_bloqueio),
        .botao_config   (botao_config),
        .col_matriz     (col_matriz),
        .lin_matriz     (lin_matriz),
        .dispHEX0       (dispHEX0),
        .dispHEX1       (dispHEX1),
        .dispHEX2       (dispHEX2),
        .dispHEX3       (dispHEX3),
        .dispHEX4       (dispHEX4),
        .dispHEX5       (dispHEX5),
        .tranca         (tranca),
        .bip            (bip)
    );

    // Clock real de 50 MHz (período = 20 ns)
    logic rodar_clk_50m = 1'b1;
    always begin
        if (rodar_clk_50m) #10 clk = ~clk;
        else               #100;
    end

    // Clock acelerado de 1 kHz para cenários de dezenas de segundos
    logic tb_clk_1khz = 1'b0;
    logic rodar_clk_1k = 1'b0;
    always begin
        if (rodar_clk_1k) #500 tb_clk_1khz = ~tb_clk_1khz;
        else              #100;
    end

    function automatic logic todos_apagados();
        return (dispHEX5 === SEG_OFF && dispHEX4 === SEG_OFF && dispHEX3 === SEG_OFF &&
                dispHEX2 === SEG_OFF && dispHEX1 === SEG_OFF && dispHEX0 === SEG_OFF);
    endfunction

    function automatic logic todos_tracos();
        return (dispHEX5 === SEG_TRACO && dispHEX4 === SEG_TRACO && dispHEX3 === SEG_TRACO &&
                dispHEX2 === SEG_TRACO && dispHEX1 === SEG_TRACO && dispHEX0 === SEG_TRACO);
    endfunction

    task automatic verificar(input string nome, input logic cond);
        if (cond) begin
            $display("[OK]   %s", nome);
            testes_ok++;
        end else begin
            $display("[ERRO] %s | tranca=%b bip=%b lin=%b HEX5..0=%h_%h_%h_%h_%h_%h",
                     nome, tranca, bip, lin_matriz,
                     dispHEX5, dispHEX4, dispHEX3, dispHEX2, dispHEX1, dispHEX0);
            erros++;
        end
    endtask

    task automatic esperar_1khz(input int n);
        repeat (n) @(posedge tb_clk_1khz);
        #1;
    endtask

    task automatic soltar_todas_teclas();
        tecla_row[0] = 4'b1111;
        tecla_row[1] = 4'b1111;
        tecla_row[2] = 4'b1111;
        tecla_row[3] = 4'b1111;
    endtask

    task automatic set_tecla(input byte k, input logic pressionar);
        logic val;
        val = pressionar ? 1'b0 : 1'b1;
        case (k)
            "1": tecla_row[0][3] = val;
            "2": tecla_row[0][2] = val;
            "3": tecla_row[0][1] = val;
            "A": tecla_row[0][0] = val;
            "4": tecla_row[1][3] = val;
            "5": tecla_row[1][2] = val;
            "6": tecla_row[1][1] = val;
            "B": tecla_row[1][0] = val;
            "7": tecla_row[2][3] = val;
            "8": tecla_row[2][2] = val;
            "9": tecla_row[2][1] = val;
            "C": tecla_row[2][0] = val;
            "*": tecla_row[3][3] = val;
            "0": tecla_row[3][2] = val;
            "#": tecla_row[3][1] = val;
            "D": tecla_row[3][0] = val;
        endcase
    endtask

    task automatic apertar_tecla(input byte k);
        set_tecla(k, 1'b1);
        esperar_1khz(115);
        set_tecla(k, 1'b0);
        esperar_1khz(115);
    endtask

    task automatic digitar_texto(input string s);
        for (int i = 0; i < s.len(); i++) begin
            apertar_tecla(s[i]);
        end
    endtask

    task automatic enviar_perfil(input byte n);
        set_tecla("A", 1'b1);
        esperar_1khz(115);
        set_tecla(n, 1'b1);
        esperar_1khz(115);
        set_tecla(n, 1'b0);
        set_tecla("A", 1'b0);
        esperar_1khz(115);
    endtask

    task automatic login_completo(input byte perfil, input string senha);
        enviar_perfil(perfil);
        digitar_texto(senha);
        apertar_tecla("*");
    endtask

    task automatic pulsar_botao_interno();
        botao_interno = 1'b1;
        esperar_1khz(108);
        botao_interno = 1'b0;
        esperar_1khz(108);
    endtask

    task automatic pulsar_botao_config();
        botao_config = 1'b1;
        esperar_1khz(108);
        botao_config = 1'b0;
        esperar_1khz(108);
    endtask

    task automatic mudar_porta(input logic fechada);
        sensor_contato = fechada;
        esperar_1khz(108);
    endtask

    task automatic aplicar_reset_filtrado(input int ciclos_ativos);
        // 102 ciclos para entrar no rst filtrado + ciclos_ativos desejados
        rst = 1'b1;
        esperar_1khz(ciclos_ativos);
        rst = 1'b0;
        esperar_1khz(115);
    endtask

    logic [3:0] lin_seq [0:3];
    logic       b1, g1, b2, g2, b3, g3;

    initial begin
        soltar_todas_teclas();

        $display("======================================================================");
        $display("  SUITE COMPLETA DE TESTES CAIXA-PRETA - FECHADURA ELETRONICA V2");
        $display("======================================================================");

        // =====================================================================
        // G0: ENERGIZAÇÃO (SEM RESET), DIVISOR 50 MHz -> 1 kHz E VARREDURA
        // =====================================================================
        #1;
        verificar("G0.1 Energizacao sem reset: tranca=1, bip=0 e 6 displays apagados",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());

        repeat (25000) @(posedge clk);
        #1;
        verificar("G0.2 Divisor 50MHz->1kHz sobe em exatos 25000 ciclos", dut.clk_1khz === 1'b1);

        rst = 1'b1;
        repeat (25000) @(posedge clk);
        #1;
        verificar("G0.3 Divisor nao trava durante rst=1 e fecha 1kHz em 50000 ciclos", dut.clk_1khz === 1'b0);
        rst = 1'b0;

        // Acelera clock de 1 kHz para os demais testes funcionais
        rodar_clk_50m = 1'b0;
        rodar_clk_1k  = 1'b1;
        force dut.clk_1khz = tb_clk_1khz;
        esperar_1khz(4);

        // Verifica ordem de varredura das linhas: 0111 -> 1011 -> 1101 -> 1110
        for (int i = 0; i < 4; i++) begin
            lin_seq[i] = lin_matriz;
            esperar_1khz(1);
        end
        verificar("G0.4 Varredura continua de lin_matriz (1 linha ativa em 0 por ciclo)",
                  (lin_seq[0] != lin_seq[1]) && (lin_seq[1] != lin_seq[2]) &&
                  (lin_seq[2] != lin_seq[3]) && (lin_matriz === lin_seq[0]));

        // =====================================================================
        // G1: DEBOUNCE DE 100 CICLOS EM TODAS AS 5 ENTRADAS + TECLADO + 1 BIP CURTO
        // =====================================================================
        botao_interno = 1'b1; esperar_1khz(85); botao_interno = 1'b0; esperar_1khz(30);
        botao_config  = 1'b1; esperar_1khz(85); botao_config  = 1'b0; esperar_1khz(30);
        botao_bloqueio= 1'b1; esperar_1khz(85); botao_bloqueio= 1'b0; esperar_1khz(30);
        rst           = 1'b1; esperar_1khz(85); rst           = 1'b0; esperar_1khz(30);
        set_tecla("1", 1'b1); esperar_1khz(65); set_tecla("1", 1'b0); esperar_1khz(30);
        verificar("G1.1 Ruidos < 100 ciclos em botoes, rst e teclado sao rejeitados",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());

        // Aciona botao_interno e mede o 1 bip curto (100 ciclos)
        botao_interno = 1'b1;
        esperar_1khz(104);
        verificar("G1.2 Botao interno abre tranca apos debounce e inicia 1 bip curto",
                  tranca === 1'b0 && bip === 1'b1);
        esperar_1khz(60);
        verificar("G1.3 Bip curto continua ativo aos ~60 ciclos", bip === 1'b1);
        botao_interno = 1'b0;
        esperar_1khz(55);
        verificar("G1.4 Bip curto encerra apos 100 ciclos", bip === 1'b0);
        esperar_1khz(60); // termina soltura do botao_interno

        // =====================================================================
        // G2: PORTA ABERTA, BOTAO INTERNO IGNORADO COM PORTA ABERTA, CANCELAMENTO DE TRAVAMENTO
        // =====================================================================
        // Ruído no sensor_contato (< 100 ciclos) não deve abrir porta
        sensor_contato = 1'b0; esperar_1khz(80); sensor_contato = 1'b1; esperar_1khz(30);
        verificar("G2.1 Ruido de 80 ciclos em sensor_contato e ignorado", todos_apagados());

        // Abre a porta de verdade
        mudar_porta(1'b0);
        verificar("G2.2 Porta aberta inicia contagem em 05 nos displays HEX1..HEX0",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_5 && dispHEX2 === SEG_OFF && dispHEX5 === SEG_OFF);

        // Com porta aberta e tranca aberta, botao_interno deve ser ignorado
        pulsar_botao_interno();
        verificar("G2.3 Botao interno com porta aberta nao fecha a tranca", tranca === 1'b0);

        // Verifica contagem regressiva passando por 03 até 00 e bip contínuo
        esperar_1khz(2000);
        verificar("G2.4 Contagem regressiva decrementa (exibe 03 apos ~2.2s)",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_3 && bip === 1'b0);
        esperar_1khz(2900);
        verificar("G2.5 Fim de bip_time exibe 00 e aciona bip continuo",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_0 && bip === 1'b1);

        // Fecha a porta: bip desliga, displays apagam e começa travamento automático (5s)
        mudar_porta(1'b1);
        verificar("G2.6 Fechar porta desliga bip continuo e apaga displays",
                  bip === 1'b0 && todos_apagados() && tranca === 1'b0);

        // Espera apenas 2.5s (< 5s) e REABRE a porta -> deve cancelar o travamento!
        esperar_1khz(2500);
        mudar_porta(1'b0);
        esperar_1khz(3200);
        verificar("G2.7 Reabrir porta antes de 5s cancela travamento automatico e reinicia contagem",
                  tranca === 1'b0 && dispHEX1 === SEG_0 && dispHEX0 === SEG_2);

        // Fecha a porta e espera os 5s completos -> tranca fecha!
        mudar_porta(1'b1);
        esperar_1khz(5010);
        verificar("G2.8 Porta fechada por 5s completos trava automaticamente (tranca=1)",
                  tranca === 1'b1 && todos_apagados());

        // Porta aberta com tranca fechada (porta forçada): nenhuma ação especial
        mudar_porta(1'b0);
        esperar_1khz(500);
        verificar("G2.9 Porta aberta com tranca=1 nao liga contagem nem bip",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());
        mudar_porta(1'b1);

        // =====================================================================
        // G3: REGRAS DO TECLADO E LOGIN (SEM PERFIL, #, JANELA 5s, TIMEOUT, TROCA DE PERFIL, LETRAS)
        // =====================================================================
        // Senha digitada sem perfil (1234*) -> ignorada, sem erro e sem bip
        digitar_texto("1234");
        apertar_tecla("*");
        verificar("G3.1 Senha + * sem perfil escolhido e ignorada sem erro",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());

        // Perfil A+0 cancelado com # -> 1234* depois é ignorado
        enviar_perfil("0");
        apertar_tecla("#");
        digitar_texto("1234");
        apertar_tecla("*");
        verificar("G3.2 Tecla # descarta o perfil escolhido",
                  tranca === 1'b1 && todos_apagados());

        // Perfil A+0 seguido de espera > 5000 ciclos -> janela expira em silêncio
        enviar_perfil("0");
        esperar_1khz(5100);
        verificar("G3.3 Janela de 5s do perfil expira em silencio",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());
        digitar_texto("1234");
        apertar_tecla("*");
        verificar("G3.4 * apos expirar janela de 5s e ignorado sem contar erro",
                  tranca === 1'b1 && todos_apagados());

        // Timeout de digitação no teclado (digita '1', para por 5000 ciclos) -> 1 bip longo (1000 ciclos)
        apertar_tecla("1");
        esperar_1khz(4950);
        verificar("G3.5 Timeout do teclado com tranca fechada gera 1 bip longo", bip === 1'b1);
        esperar_1khz(450);
        verificar("G3.6 Bip longo permanece ativo por ~500ms", bip === 1'b1);
        esperar_1khz(650);
        verificar("G3.7 Bip longo desliga apos 1000 ciclos", bip === 1'b0);

        // Letra B segurada por >= 5000 ciclos -> ignorada pelo Operacional
        set_tecla("B", 1'b1);
        esperar_1khz(5150);
        set_tecla("B", 1'b0);
        esperar_1khz(150);
        verificar("G3.8 Letra B isolada (>=5s) e ignorada pelo Operacional",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());

        // A segurado com troca de número antes de soltar A (A + 3, solta 3, aperta 0, solta tudo -> vale A+0!)
        // + senha com dígitos extras antes e depois (98 1234 7 *)
        set_tecla("A", 1'b1); esperar_1khz(115);
        set_tecla("3", 1'b1); esperar_1khz(115);
        set_tecla("3", 1'b0); esperar_1khz(115);
        set_tecla("0", 1'b1); esperar_1khz(115);
        set_tecla("0", 1'b0); set_tecla("A", 1'b0); esperar_1khz(115);
        digitar_texto("9812347");
        apertar_tecla("*");
        verificar("G3.9 Em A+n vale ultimo numero (A+3->0) e aceita digitos extras (9812347*)",
                  tranca === 1'b0);

        // Fecha tranca com botão interno e testa troca de perfil A+2 -> A+0 dentro da janela
        pulsar_botao_interno();
        enviar_perfil("2");
        enviar_perfil("0");
        digitar_texto("1234");
        apertar_tecla("*");
        verificar("G3.10 Novo A+n dentro da janela troca perfil (A+2 -> A+0) e abre",
                  tranca === 1'b0);

        // =====================================================================
        // G4: AUTENTICACAO E SETUP COMPLETO (MENUS 00..15, AUTO-REPETICAO, SATURACAO, INATIVIDADE)
        // =====================================================================
        // Com porta ainda fechada, botao_config deve ser ignorado!
        pulsar_botao_config();
        enviar_perfil("0");
        digitar_texto("1234");
        apertar_tecla("*");
        verificar("G4.1 botao_config com porta fechada e ignorado",
                  tranca === 1'b0 && todos_apagados());

        // Abre porta -> inicia contagem 05; pede Setup e cancela com # sem reiniciar contagem!
        mudar_porta(1'b0);
        esperar_1khz(1800);
        pulsar_botao_config();
        apertar_tecla("#");
        verificar("G4.2 # na autenticacao cancela sem reiniciar contagem do bip (mostra 03)",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_3);

        // Pede Setup novamente, erra a senha master (9999*) -> 3 bips curtos, não mostra traços, continua na autenticação
        pulsar_botao_config();
        enviar_perfil("1"); // A+1 deve ser ignorado na autenticação
        enviar_perfil("0");
        digitar_texto("9999");
        set_tecla("*", 1'b1);
        esperar_1khz(115);
        b1 = bip; // 1º bip curto
        set_tecla("*", 1'b0);
        esperar_1khz(115);
        verificar("G4.3 Master errada na autenticacao gera bip de erro sem mostrar tracos",
                  b1 === 1'b1 && dispHEX5 === SEG_OFF && dispHEX2 === SEG_OFF);
        esperar_1khz(1050); // aguarda 1s de teclado inoperante

        // Autentica com A+0 + 1234 + * -> entra no Menu 00 sem bip
        login_completo("0", "1234");
        esperar_1khz(5);
        verificar("G4.4 Master correta entra no Setup Menu 00 com bip desligado",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_0 && dispHEX0 === SEG_OFF && bip === 1'b0);

        // Menu 00: valores fora de 1..15 (0* e 16*) são ignorados
        digitar_texto("0");  apertar_tecla("*");
        digitar_texto("16"); apertar_tecla("*");
        verificar("G4.5 Menu 00 ignora menus invalidos (0* e 16*)",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_0);

        // Menu 00 com 3 dígitos "105*" -> usa últimos 2 dígitos = Menu 05 (Usuário 1)
        digitar_texto("105"); apertar_tecla("*");
        verificar("G4.6 '105*' no Menu 00 abre Menu 05 (usa 2 ultimos digitos)",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_5);

        // Menu 05: senha com menos de 4 dígitos (123*) é descartada e fica no 05
        digitar_texto("123"); apertar_tecla("*");
        verificar("G4.7 Senha curta (N=3) e rejeitada e permanece no Menu 05",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_5);

        // Menu 05: cadastra "5555" usando AUTO-REPETIÇÃO da tecla '5' (segura ~4300 ciclos = 1 + 3 repetições)!
        set_tecla("5", 1'b1);
        esperar_1khz(4300);
        set_tecla("5", 1'b0);
        esperar_1khz(120);
        apertar_tecla("*");
        verificar("G4.8 Senha de 4 digitos gerada por auto-repeticao salva no Menu 05 e volta ao 00",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_0);

        // Menu 11 (Usuário 7): 15 dígitos -> salva os 12 últimos (456789012345)
        digitar_texto("11"); apertar_tecla("*");
        digitar_texto("123456789012345"); apertar_tecla("*");
        verificar("G4.9 Senha de 15 digitos no Menu 11 salva 12 ultimos e volta ao 00",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_0);

        // Menu 01 (bip_status): valor inválido 9* permanece no 01; 0* desativa bip contínuo
        digitar_texto("1"); apertar_tecla("*");
        digitar_texto("9"); apertar_tecla("*");
        verificar("G4.10 Menu 01 ignora digito diferente de 0/1",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_1);
        digitar_texto("0"); apertar_tecla("*");

        // Menu 02 (bip_time): testa saturação inferior (<5 -> 5) e depois configura 6s
        digitar_texto("2"); apertar_tecla("*");
        digitar_texto("2"); apertar_tecla("*"); // vira 5
        digitar_texto("2"); apertar_tecla("*");
        digitar_texto("6"); apertar_tecla("*"); // vira 6

        // Menu 03 (tranca_aut_time): testa saturação superior (99 -> 60) e depois volta para 5s
        digitar_texto("3");  apertar_tecla("*");
        digitar_texto("99"); apertar_tecla("*");
        digitar_texto("3");  apertar_tecla("*");
        digitar_texto("2");  apertar_tecla("*"); // <5 satura em 5s!

        // Menu 04 (senha_master): altera master para 4321
        digitar_texto("4");    apertar_tecla("*");
        digitar_texto("4321"); apertar_tecla("*");

        // Menu 13 e Menu 14: visitante = 7777 com 2 usos
        digitar_texto("13");   apertar_tecla("*");
        digitar_texto("7777"); apertar_tecla("*");
        digitar_texto("14");   apertar_tecla("*");
        digitar_texto("2");    apertar_tecla("*");

        // # vai ao Menu 15, # no Menu 15 volta ao 00, # -> 15 -> * sai salvando!
        apertar_tecla("#");
        verificar("G4.11 # leva ao Menu 15", dispHEX5 === SEG_1 && dispHEX4 === SEG_5);
        apertar_tecla("#");
        verificar("G4.12 # no Menu 15 volta ao Menu 00", dispHEX5 === SEG_0 && dispHEX4 === SEG_0);
        apertar_tecla("#");
        apertar_tecla("*");
        esperar_1khz(10);

        // Ao sair do Setup com porta aberta: mostra 06 (bip_time=6) e, ao zerar, bip fica 0 (bip_status=0)!
        verificar("G4.13 Saida do Setup aplica bip_time=06 na porta aberta",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_6);
        esperar_1khz(6100);
        verificar("G4.14 Com bip_status=0 contagem chega em 00 mas bip continuo fica desligado",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_0 && bip === 1'b0);

        // Reentra no Setup com a NOVA master 4321, reativa bip_status=1, coloca bip_time=5 e sai por INATIVIDADE (60s)!
        pulsar_botao_config();
        login_completo("0", "4321");
        esperar_1khz(5);
        verificar("G4.15 Nova senha master 4321 autentica entrada no Setup",
                  dispHEX5 === SEG_0 && dispHEX4 === SEG_0);
        digitar_texto("1"); apertar_tecla("*");
        digitar_texto("1"); apertar_tecla("*"); // bip_status = 1
        digitar_texto("2"); apertar_tecla("*");
        digitar_texto("5"); apertar_tecla("*"); // bip_time = 5

        // Aguarda 60000 ciclos sem tocar no teclado -> Setup deve encerrar salvando o que foi confirmado!
        esperar_1khz(60050);
        verificar("G4.16 Inatividade de 60s no Setup encerra sessao salvando parametros (porta=05)",
                  dispHEX1 === SEG_0 && dispHEX0 === SEG_5);

        // Fecha porta e aguarda os 5s (saturados de 2->5 no Menu 03) para travar
        mudar_porta(1'b1);
        esperar_1khz(5020);
        verificar("G4.17 Saturação inferior do Menu 03 (2->5s) travou porta em 5s", tranca === 1'b1);

        // =====================================================================
        // G5: PERFIS USUARIO 1 (5555), USUARIO 7 (12 DIGITOS), NAO CADASTRADO E VISITANTE (2 USOS)
        // =====================================================================
        // Usuário 1 (cadastrado via auto-repetição "5555")
        login_completo("1", "5555");
        verificar("G5.1 Usuario 1 abre com senha '5555' gravada por auto-repeticao", tranca === 1'b0);
        pulsar_botao_interno(); // fecha

        // Usuário 7 (12 últimos dígitos: 456789012345)
        login_completo("7", "456789012345");
        verificar("G5.2 Usuario 7 abre com senha de 12 digitos '456789012345'", tranca === 1'b0);
        pulsar_botao_interno(); // fecha

        // Usuário 2 (não cadastrado = SENHA_VAZIA) -> conta como erro (1 traço)!
        login_completo("2", "1234");
        verificar("G5.3 Perfil nao cadastrado (A+2) gera senha errada (1 traco)",
                  tranca === 1'b1 && dispHEX0 === SEG_TRACO && dispHEX1 === SEG_OFF);
        pulsar_botao_interno(); // abre e zera erro
        pulsar_botao_interno(); // fecha

        // Visitante (A+9, senha 7777, 2 usos): gasta 1º uso (sobra 1)
        login_completo("9", "7777");
        verificar("G5.4 Visitante abre no 1o uso (restam 1)", tranca === 1'b0);

        // Entra no Setup e sai SEM mexer no Menu 14 -> usos NÃO deve recarregar para 2!
        mudar_porta(1'b0);
        pulsar_botao_config();
        login_completo("0", "4321");
        esperar_1khz(5);
        apertar_tecla("#");
        apertar_tecla("*");
        esperar_1khz(10);
        mudar_porta(1'b1);
        pulsar_botao_interno(); // fecha tranca

        // Gasta o 2º uso do visitante (sobra 0)
        login_completo("9", "7777");
        verificar("G5.5 Visitante abre no 2o uso (sem recarga indevida, restam 0)", tranca === 1'b0);
        pulsar_botao_interno(); // fecha

        // 3ª tentativa do visitante (0 usos): deve ser ignorado SEM erro e SEM bip!
        login_completo("9", "7777");
        verificar("G5.6 Visitante esgotado (0 usos) e ignorado sem erro nem traco",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());

        // =====================================================================
        // G6: SENHA ERRADA (3 BIPS CURTOS, 60s ZERA ERROS), BLOQUEIO 5s->10s->20s E LIBERACAO
        // =====================================================================
        // Faz 1 erro e amostra exatamente o padrão de 3 bips curtos (100 ON, 100 OFF, 100 ON, 100 OFF, 100 ON)
        enviar_perfil("0");
        digitar_texto("0000");
        set_tecla("*", 1'b1);
        esperar_1khz(115); // ~10 ciclos dentro do 1º bip
        b1 = bip;
        set_tecla("*", 1'b0);
        esperar_1khz(115); // ~125 ciclos (1º intervalo OFF)
        g1 = bip;
        esperar_1khz(100); // ~225 ciclos (2º bip ON)
        b2 = bip;
        esperar_1khz(100); // ~325 ciclos (2º intervalo OFF)
        g2 = bip;
        esperar_1khz(100); // ~425 ciclos (3º bip ON)
        b3 = bip;
        esperar_1khz(100); // ~525 ciclos (fim do padrão)
        g3 = bip;
        verificar("G6.1 Padrao exato de 3 bips curtos (1-0-1-0-1-0) e 1 traco no display",
                  b1 === 1'b1 && g1 === 1'b0 && b2 === 1'b1 && g2 === 1'b0 && b3 === 1'b1 && g3 === 1'b0 &&
                  dispHEX0 === SEG_TRACO && dispHEX1 === SEG_OFF);

        // Aguarda completar 60000 ciclos sem nova tentativa -> erro zera e display apaga!
        esperar_1khz(60000);
        verificar("G6.2 60s sem nova tentativa com 1..4 erros zera contador e apaga traco",
                  todos_apagados());

        // 5 erros seguidos -> verifica 1..4 traços e bloqueio nível 1 (5000 ciclos)
        for (int e = 1; e <= 5; e++) begin
            login_completo("0", "0000");
            if (e == 2) verificar("G6.3 2o erro exibe 2 tracos (HEX1..0)",
                                  dispHEX1 === SEG_TRACO && dispHEX0 === SEG_TRACO && dispHEX2 === SEG_OFF);
            if (e == 4) verificar("G6.4 4o erro exibe 4 tracos (HEX3..0)",
                                  dispHEX3 === SEG_TRACO && dispHEX0 === SEG_TRACO && dispHEX4 === SEG_OFF);
            if (e < 5)  esperar_1khz(1050);
        end
        verificar("G6.5 5o erro inicia Bloqueio Nivel 1 (5s) com 6 tracos fixos", todos_tracos());

        // Durante o bloqueio (ex: +2500 ciclos), traços são FIXOS (não piscam em 750ms)
        esperar_1khz(2650);
        verificar("G6.6 Durante bloqueio os 6 tracos permanecem fixos", todos_tracos());

        // Completa os 5000 ciclos do Bloqueio Nível 1 -> entra em LIBERAÇÃO (pisca 1 Hz: 500 aceso / 500 apagado)
        // Nota: login_completo aguardou ~125 ciclos após a confirmação do * antes de G6.5
        esperar_1khz(2350); // total ~5125 ciclos desde o 5º erro (~125 ciclos dentro da Liberação: fase acesa!)
        verificar("G6.7 Fim do Bloqueio 5s entra em Liberacao com pisca inicialmente ACESO", todos_tracos());
        esperar_1khz(500);  // ~625 ciclos dentro da Liberação (fase apagada!)
        verificar("G6.8 Pisca de 1 Hz na Liberacao alterna para APAGADO nos 500ms seguintes", todos_apagados());

        // Aguarda terminar os 15000 ciclos da janela de pisca -> apaga; um toque reinicia o pisca ACESO!
        esperar_1khz(14600);
        verificar("G6.9 Apos 15s na Liberacao os tracos param de piscar e apagam", todos_apagados());
        apertar_tecla("1");
        verificar("G6.10 Toque no teclado na Liberacao reinicia janela de 15s com tracos ACESOS", todos_tracos());
        esperar_1khz(5150); // limpa buffer por timeout antes da tentativa

        // Tentativa errada na Liberação (com outro perfil A+1!) -> Bloqueio Nível 2 (10000 ciclos)
        login_completo("1", "0000");
        esperar_1khz(7500); // em 7.5s ainda DEVE estar bloqueado (nível 2 = 10s, não 5s!)
        verificar("G6.11 Erro na Liberacao eleva para Bloqueio Nivel 2 (10s: ainda bloqueado aos 7.6s)",
                  todos_tracos());
        esperar_1khz(3150); // ~10775 ciclos -> aos ~775ms da nova Liberação deve estar na fase APAGADA do pisca!
        verificar("G6.12 Fim do Bloqueio de 10s retorna a Liberacao (piscando)", todos_apagados());

        // Nova tentativa errada (com A+7) -> Bloqueio Nível 3 (20000 ciclos)
        login_completo("7", "0000");
        esperar_1khz(15500); // em 15.5s ainda DEVE estar bloqueado (nível 3 = 20s!)
        verificar("G6.13 Novo erro eleva para Bloqueio Nivel 3 (20s: ainda bloqueado aos 15.6s)",
                  todos_tracos());
        esperar_1khz(5150); // ~20775 ciclos -> entrou na Liberação (fase apagada do pisca)
        verificar("G6.14 Fim do Bloqueio de 20s retorna a Liberacao", todos_apagados());

        // Aguarda 60000 ciclos sem tocar em nenhuma tecla (cont_desbloqueio) -> zera erros e nível sem abrir!
        esperar_1khz(60050);
        login_completo("0", "0000"); // se voltou ao normal, um erro agora dá APENAS 1 traço (não bloqueio!)
        verificar("G6.15 60s sem tecla na Liberacao restaura as 5 tentativas (1o erro = 1 traco)",
                  tranca === 1'b1 && dispHEX0 === SEG_TRACO && dispHEX1 === SEG_OFF);
        pulsar_botao_interno(); // abre e limpa erro
        pulsar_botao_interno(); // fecha

        // =====================================================================
        // G7: NAO PERTURBE + OS 3 NIVEIS DE RESET (<5s, 5..10s, >=10s) + RESET NO SETUP
        // =====================================================================
        // Segurar botao_bloqueio por apenas 2000 ciclos (< 3000) NÃO ativa Não Perturbe
        botao_bloqueio = 1'b1; esperar_1khz(105 + 2000); botao_bloqueio = 1'b0; esperar_1khz(115);
        login_completo("1", "5555");
        verificar("G7.1 botao_bloqueio por < 3000 ciclos nao ativa Nao Perturbe (Usuario 1 abre)",
                  tranca === 1'b0);
        pulsar_botao_interno(); // fecha

        // Segura botao_bloqueio por >= 3000 ciclos após debounce -> ativa Não Perturbe!
        botao_bloqueio = 1'b1; esperar_1khz(105 + 3010); botao_bloqueio = 1'b0; esperar_1khz(115);

        // No Não Perturbe, Usuário 1 com senha certa (5555) é IGNORADO sem erro
        login_completo("1", "5555");
        verificar("G7.2 Com Nao Perturbe ativo, Usuario 1 (A+1) e ignorado sem erro",
                  tranca === 1'b1 && bip === 1'b0 && todos_apagados());

        // RESET NÍVEL 1 (< 5000 ciclos: ex. 2000 ciclos filtrados): mantém Não Perturbe e senhas!
        aplicar_reset_filtrado(105 + 2000);
        login_completo("1", "5555");
        verificar("G7.3 Reset de estados (<5000 ciclos) preserva Nao Perturbe ativo",
                  tranca === 1'b1 && todos_apagados());

        // Master (A+0 + 4321) abre e DESATIVA o Não Perturbe
        login_completo("0", "4321");
        verificar("G7.4 Master A+0 abre tranca durante Nao Perturbe e o desativa", tranca === 1'b0);
        pulsar_botao_interno(); // fecha
        login_completo("1", "5555");
        verificar("G7.5 Apos desativar Nao Perturbe, Usuario 1 volta a abrir (reset <5s preservou senhas)",
                  tranca === 1'b0);
        pulsar_botao_interno(); // fecha

        // Reativa Não Perturbe e aplica RESET NÍVEL 2 (PARCIAL: 5000 a 9999 ciclos -> ex. 7000 ciclos filtrados)
        botao_bloqueio = 1'b1; esperar_1khz(105 + 3010); botao_bloqueio = 1'b0; esperar_1khz(115);
        aplicar_reset_filtrado(105 + 7000);

        // Não Perturbe e Master 4321 devem ter sido preservados!
        login_completo("0", "4321");
        verificar("G7.6 Reset parcial (7000 ciclos) preserva Master 4321", tranca === 1'b0);
        pulsar_botao_interno(); // fecha (Não Perturbe já foi desativado pela abertura da Master)

        // Mas Usuário 1 foi apagado para SENHA_VAZIA -> agora dá senha errada (1 traço)!
        login_completo("1", "5555");
        verificar("G7.7 Reset parcial (7000 ciclos) apagou senhas de usuarios (Usuario 1 falha com 1 traco)",
                  tranca === 1'b1 && dispHEX0 === SEG_TRACO && dispHEX1 === SEG_OFF);

        // Abre tranca e porta, entra no Setup, altera Menu 02 para 30s e aplica RESET NO MEIO DO SETUP!
        pulsar_botao_interno();
        mudar_porta(1'b0);
        pulsar_botao_config();
        login_completo("0", "4321");
        esperar_1khz(5);
        digitar_texto("2");  apertar_tecla("*");
        digitar_texto("30"); apertar_tecla("*"); // salvou 30s na sessão aberta (backup era 5s!)

        // Segura rst (<5000 ciclos): verifica Seção 3.11 DURANTE rst=1 (tranca mantém 0, bip=0, displays apagados)
        rst = 1'b1;
        esperar_1khz(500);
        verificar("G7.8 Durante rst=1 tranca aberta mantem 0, bip=0 e displays ficam apagados",
                  tranca === 1'b0 && bip === 1'b0 && todos_apagados());
        esperar_1khz(1600);
        rst = 1'b0;
        esperar_1khz(115);

        // Ao soltar rst com porta aberta e tranca aberta: descarta sessão de 30s e volta para PORTA_ABERTA com 05!
        verificar("G7.9 Reset durante Setup descarta sessao (restaura 05) e entra em porta aberta",
                  tranca === 1'b0 && dispHEX1 === SEG_0 && dispHEX0 === SEG_5);

        // Fecha porta e tranca, ativa Não Perturbe e aplica RESET NÍVEL 3 (TOTAL: >= 10000 ciclos)
        mudar_porta(1'b1);
        pulsar_botao_interno();
        botao_bloqueio = 1'b1; esperar_1khz(105 + 3010); botao_bloqueio = 1'b0; esperar_1khz(115);
        aplicar_reset_filtrado(105 + 10200);

        // Master antiga (4321) não abre mais (voltou para 1234 de fábrica)
        login_completo("0", "4321");
        verificar("G7.10 Reset total (>=10000 ciclos) restaura padrao de fabrica (4321 falha)",
                  tranca === 1'b1 && dispHEX0 === SEG_TRACO);
        esperar_1khz(1050);

        // Master de fábrica (1234) abre normalmente!
        login_completo("0", "1234");
        verificar("G7.11 Reset total restaurou senha master de fabrica (1234 abre)",
                  tranca === 1'b0);

        release dut.clk_1khz;

        $display("======================================================================");
        if (erros == 0)
            $display("  RESULTADO FINAL: %0d OK | 0 ERROS (100%% APROVADO!)", testes_ok);
        else
            $display("  RESULTADO FINAL: %0d OK | %0d ERROS", testes_ok, erros);
        $display("======================================================================");
        $finish;
    end

endmodule
