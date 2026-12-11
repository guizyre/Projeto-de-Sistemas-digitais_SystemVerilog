
// README - TESTBENCH SEQUENCIAL E COMPLETO DO MÓDULO SETUP (Fechadura v2)


//   Fechadura Eletrônica v2), simulando o barramento vindo do módulo Teclado
//   (`digitos_value` e `digitos_valid`) e os sinais de controle vindos do
//   módulo Operacional (`setup_on` e `rst`).
//   Compatível com Synopsys VCS no EDA Playground.
//
// ENTRADAS DO MÓDULO (o testbench GERA)
//   clk            Clock de 1 kHz (período = 1 ms = 1000 us).
//   rst            Reset ativo em 1 (Seção 2.4):
//                    < 5000 ciclos     -> Reset de estados
//                    5000..9999 ciclos -> Reset parcial
//                    >= 10000 ciclos   -> Reset total (SETUP_DEFAULT)
//   setup_on       Sinal vindo do Operacional (1 = inicia/mantém sessão Setup).
//   digitos_value  Barramento de 20 dígitos hexadecimais (80 bits).
//   digitos_valid  Pulso de 1 ciclo indicando evento do teclado (*, #, A+n,
//                  letras A-D ou timeout 20xE).
//
// SAÍDAS DO MÓDULO (o testbench OBSERVA E CONFERE)
//   display_en     1 quando o Setup comanda o display (nos menus 00 a 15).
//   bcd_pac        Pacote de 6 dígitos BCD: BCD5..BCD4 = número do menu (00..15)
//                  e BCD3..BCD0 = 4'hF (COD_APAGA).
//   data_setup_new Cópia atual dos parâmetros configurados no Setup (setupPac_t).
//   data_setup_ok  Sobe para 1 ao encerrar a sessão (handshake da Seção 4.4).
//
// LISTA DE BATERIAS DE TESTES
//   T1  Estado inicial (SETUP_DEFAULT) e imunidade com setup_on = 0 (Seção 4.1)
//   T2  Entrada no Setup e regras do Menu 00 (1..15, 2 últimos dígitos,
//       rejeição de N=0, 0, >15, letras, A+n e timeout 20xE) (Seções 4.2 e 4.3)
//   T3  Menu 01: Ativar/desativar bip (0 ou 1, rejeição de >=2 e N=0) (Seção 4.3)
//   T4  Menus 02 e 03: Tempos com saturação inferior (<5 -> 5) e superior (>60 -> 60)
//   T5  Menus 04 a 13: Senhas Master, Usuários 1..8 e Visitante (rejeição N<4,
//       alinhamento 4<=N<=12 e truncamento dos 12 últimos para N>12)
//   T6  Menu 14: Usos do visitante (0..9) e ativação de visitante_recarga = 1
//   T7  Navegação com '#' (atalho para Menu 15 e retorno ao 00) e Handshake de
//       saída em 3 ciclos exatos conforme Figura 12 (Seção 4.4)
//   T8  Sessão completa idêntica à Tabela da Seção 4.5 do PDF (Passos 1 a 12)
//   T9  Zerar visitante_recarga em nova sessão + Saída automática por
//       inatividade de 60.000 ciclos (ignorando timeout 20xE) (Seção 4.3)
//   T10 Reset durante sessão aberta (restauração do backup_reg) e os 3 níveis
//       de Reset na soltura (<5000, 5000..9999 e >=10000 ciclos) (Seção 2.4)
//   T11 Casos de borda extras do PDF: usuários 2..6 (Menus 06..10), Menu 14 com
//       múltiplos dígitos e zero, reinício de inatividade por A+n/Letras,
//       saída no Menu 15 com dígitos + '*' e fronteiras exatas de Reset
//       (9999 ciclos durante sessão aberta e 10000 ciclos exatos)
//
// =============================================================================

`timescale 1us / 1ns

`ifndef FECHADURA_PKG_DEFINED
`define FECHADURA_PKG_DEFINED
package fechadura_pkg;

    typedef struct packed { logic [19:0][3:0] digits; } digitosPac_t;

    // Senha: 12 dígitos, alinhada à direita, completada com F à esquerda
    typedef struct packed { logic [11:0][3:0] digits; } senhaPac_t;

    typedef struct packed {
        logic            bip_status;        // 1 = alerta de porta aberta ligado
        logic [5:0]      bip_time;          // segundos (5 a 60)
        logic [5:0]      tranca_aut_time;   // segundos (5 a 60)
        senhaPac_t       senha_master;
        senhaPac_t [8:1] senha_usuario;     // usuários 1 a 8
        senhaPac_t       senha_visitante;
        logic [3:0]      visitante_usos;    // 0 a 9 (0 = visitante desativado)
        logic            visitante_recarga; // 1 = menu 14 salvo nesta sessão do Setup
    } setupPac_t;

    // Displays: BCD0 é o campo menos significativo e vai para HEX0
    typedef struct packed {
        logic [3:0] BCD5, BCD4, BCD3, BCD2, BCD1, BCD0;
    } bcdPac_t;

    localparam logic [3:0] COD_TRACO   = 4'hA; // "-"
    localparam logic [3:0] COD_E       = 4'hE; // "E"
    localparam logic [3:0] COD_APAGA   = 4'hF; // display apagado
    localparam senhaPac_t  SENHA_VAZIA = '1;   // 12 x F

    localparam setupPac_t SETUP_DEFAULT = {
        1'b1,                  // bip_status
        6'd5,                  // bip_time
        6'd5,                  // tranca_aut_time
        48'hFFFF_FFFF_1234,    // senha_master
        {8{SENHA_VAZIA}},      // senha_usuario[8:1]
        SENHA_VAZIA,           // senha_visitante
        4'd0,                  // visitante_usos
        1'b0                   // visitante_recarga
    };
endpackage
`endif

import fechadura_pkg::*;

module tb_setup;

  
   // 1. SINAIS E INSTANCIAÇÃO DO DUT (Device Under Test)
  
    logic        clk;
    logic        rst;
    logic        setup_on;
    digitosPac_t digitos_value;
    logic        digitos_valid;
    logic        display_en;
    bcdPac_t     bcd_pac;
    setupPac_t   data_setup_new;
    logic        data_setup_ok;

    int erros     = 0;
    int testes_ok = 0;

    setup dut (
        .clk            (clk),
        .rst            (rst),
        .setup_on       (setup_on),
        .digitos_value  (digitos_value),
        .digitos_valid  (digitos_valid),
        .display_en     (display_en),
        .bcd_pac        (bcd_pac),
        .data_setup_new (data_setup_new),
        .data_setup_ok  (data_setup_ok)
    );


    // 2. GERAÇÃO DE CLOCK (1 kHz -> Período = 1000 us = 1 ms) E WAVEFORM
 
    initial begin
        clk = 1'b0;
        forever #500 clk = ~clk;
    end

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(1, tb_setup);
        $dumpvars(0, tb_setup.dut.ESTADO);
    end


    // 3. FUNÇÕES E TASKS AUXILIARES DE SIMULAÇÃO E VERIFICAÇÃO


    // Constrói o valor esperado de bcd_pac para um menu de 0 a 15
    function automatic bcdPac_t bcd_menu(input logic [3:0] num_menu);
        logic [3:0] dez, uni;
        dez = (num_menu >= 4'd10) ? 4'd1 : 4'd0;
        uni = (num_menu >= 4'd10) ? (num_menu - 4'd10) : num_menu;
        return {dez, uni, COD_APAGA, COD_APAGA, COD_APAGA, COD_APAGA};
    endfunction

    // Avança N bordas de subida de clk e posiciona 1 us após a borda (#1)
    task automatic esperar_ciclos(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    // Verifica uma condição booleana e imprime [OK] ou [ERRO] detalhado
    task automatic verificar(input string nome_teste, input logic condicao);
        if (condicao) begin
            $display("[OK]   %s", nome_teste);
            testes_ok++;
        end else begin
            $display("[ERRO] %s | ESTADO=%0d | display_en=%b | bcd_pac=%h | ok=%b",
                     nome_teste, dut.ESTADO, display_en, bcd_pac, data_setup_ok);
            erros++;
        end
    endtask

    // Simula a entrada no Setup comandada pelo Operacional (subida de setup_on)
    task automatic iniciar_sessao_setup();
        setup_on = 1'b1;
        esperar_ciclos(1);
    endtask

    // Simula digitação de números seguida do pulso de confirmação '*' (1 ciclo)
    // e limpeza para 20xF no ciclo seguinte (igual ao módulo decodificador_de_teclado)
    task automatic enviar_asterisco(input logic [79:0] padrao_barramento);
        // 1. Mostra o valor sendo digitado no barramento antes do '*' (1 ciclo)
        digitos_value = padrao_barramento;
        digitos_valid = 1'b0;
        esperar_ciclos(1);

        // 2. Pulso de 1 ciclo de digitos_valid com os dígitos no barramento
        digitos_value = padrao_barramento;
        digitos_valid = 1'b1;
        esperar_ciclos(1);

        // 3. Limpeza pós-pulso do teclado (volta a 20xF e valid=0)
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    // Simula o aperto de '*' sem nenhum dígito digitado (barramento = 20xF)
    task automatic enviar_asterisco_vazio();
        digitos_value = {20{4'hF}};
        digitos_valid = 1'b1;
        esperar_ciclos(1);
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    // Simula o pulso da tecla '#' (padrão F...FAB em digitos_value com valid=1)
    task automatic enviar_hash();
        digitos_value = {{18{4'hF}}, 8'hAB};
        digitos_valid = 1'b1;
        esperar_ciclos(1);
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    // Simula o pulso de um evento qualquer (ex.: A+n, Letra A..D ou Timeout 20xE)
    task automatic enviar_pulso_evento(input logic [79:0] padrao_evento);
        digitos_value = padrao_evento;
        digitos_valid = 1'b1;
        esperar_ciclos(1);
        digitos_valid = 1'b0;
        digitos_value = {20{4'hF}};
    endtask

    // Executa e verifica o Handshake de saída de 3 ciclos da Seção 4.4 / Figura 12
    // (Assume que o evento de saída — '*' no Menu 15 ou inatividade — acabou de ocorrer)
    task automatic verificar_e_concluir_handshake(input string prefixo);
        // Passo 6 da Figura 12 (ciclo atual, logo após o gatilho de saída):
        // Setup já levantou data_setup_ok = 1 e baixou display_en = 0
        verificar({prefixo, " - Passo 6 (Fig 12): data_setup_ok=1 e display_en=0"},
                  (data_setup_ok == 1'b1 && display_en == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        // Passo 7 da Figura 12 (próximo ciclo):
        // O Operacional enxerga data_setup_ok=1, copia data_setup_new e baixa setup_on=0
        esperar_ciclos(1);
        setup_on = 1'b0;
        verificar({prefixo, " - Passo 7 (Fig 12): Operacional baixa setup_on=0 com data_setup_ok ainda em 1"},
                  (data_setup_ok == 1'b1 && display_en == 1'b0));

        // Passo 8 da Figura 12 (ciclo seguinte):
        // O Setup vê setup_on=0, baixa data_setup_ok=0 e fica PARADO
        esperar_ciclos(1);
        verificar({prefixo, " - Passo 8 (Fig 12): Setup baixa data_setup_ok=0 e volta a PARADO"},
                  (data_setup_ok == 1'b0 && display_en == 1'b0));
    endtask


    // 4. SEQUÊNCIA PRINCIPAL DE TESTES (T1 A T10)
   
    initial begin
        $display("=========================================================================");
        $display(" INICIANDO TESTBENCH DO MODULO SETUP - FECHADURA ELETRONICA V2 ");
        $display("=========================================================================");

        // Inicialização dos sinais na partida (t = 0)
        rst           = 1'b0;
        setup_on      = 1'b0;
        digitos_value = {20{4'hF}};
        digitos_valid = 1'b0;
        esperar_ciclos(2);

        // TESTE 1: Estado Inicial (Padrão de Fábrica) e Imunidade com setup_on=0
        $display("\n--- [T1] Estado Inicial (SETUP_DEFAULT) e Setup Inativo (setup_on=0) ---");
        verificar("T1.1 - Ao energizar: display_en=0, data_setup_ok=0 e bcd_pac apagado (6xF)",
                  (display_en == 1'b0 && data_setup_ok == 1'b0 && bcd_pac == {6{COD_APAGA}}));

        verificar("T1.2 - Ao energizar: data_setup_new igual a SETUP_DEFAULT",
                  (data_setup_new == SETUP_DEFAULT &&
                   data_setup_new.bip_status        == 1'b1 &&
                   data_setup_new.bip_time          == 6'd5 &&
                   data_setup_new.tranca_aut_time   == 6'd5 &&
                   data_setup_new.senha_master      == 48'hFFFF_FFFF_1234 &&
                   data_setup_new.senha_usuario     == {8{SENHA_VAZIA}} &&
                   data_setup_new.senha_visitante   == SENHA_VAZIA &&
                   data_setup_new.visitante_usos    == 4'd0 &&
                   data_setup_new.visitante_recarga == 1'b0));

        // Envia teclas enquanto setup_on = 0 (Setup deve ignorar tudo)
        enviar_asterisco({{19{4'hF}}, 4'd1});
        enviar_hash();
        verificar("T1.3 - Com setup_on=0, pulsos do teclado sao ignorados (continua PARADO)",
                  (display_en == 1'b0 && data_setup_ok == 1'b0 && data_setup_new == SETUP_DEFAULT));

        // TESTE 2: Entrada no Setup e Regras do Menu 00 (Seções 4.2 e 4.3)
        $display("\n--- [T2] Entrada no Setup e Regras de Navegacao do Menu 00 ---");
        iniciar_sessao_setup();
        verificar("T2.1 - Subida de setup_on: ativa display_en=1 e inicia no Menu 00 (HEX5..4=00)",
                  (display_en == 1'b1 && bcd_pac == bcd_menu(0) && data_setup_ok == 1'b0));

        // Entradas inválidas no Menu 00: N=0 (* sozinho), 0*, 00*, 16*, 99*
        enviar_asterisco_vazio();
        verificar("T2.2 - Menu 00 ignora '*' sem digitos (N=0) e permanece no 00",
                  (bcd_pac == bcd_menu(0)));

        enviar_asterisco({{19{4'hF}}, 4'd0});
        enviar_asterisco({{18{4'hF}}, 8'h00});
        enviar_asterisco({{18{4'hF}}, 8'h16});
        enviar_asterisco({{18{4'hF}}, 8'h99});
        verificar("T2.3 - Menu 00 ignora valores fora de 1..15 (0, 00, 16, 99) e permanece no 00",
                  (bcd_pac == bcd_menu(0)));

        // Eventos ignorados: A+3, Letra B, Timeout 20xE
        enviar_pulso_evento({{18{4'hF}}, 8'hA3}); // A+3
        enviar_pulso_evento({{19{4'hF}}, 4'hB});  // Letra B
        enviar_pulso_evento({20{4'hE}});          // Timeout 20xE
        verificar("T2.4 - Menu 00 ignora eventos A+n, Letras (A..D) e Timeout (20xE)",
                  (bcd_pac == bcd_menu(0) && display_en == 1'b1));

        // Regra dos 2 últimos dígitos no Menu 00: "1 0 5 *" vale 05 (Seção 4.3)
        enviar_asterisco({{17{4'hF}}, 12'h105});
        verificar("T2.5 - Menu 00 com '1 0 5 *' usa os 2 ultimos digitos (05) e vai ao Menu 05",
                  (bcd_pac == bcd_menu(5)));

        // Usa '#' para ir ao Menu 15 e '#' novamente para voltar ao Menu 00
        enviar_hash();
        verificar("T2.6 - Tecla '#' no Menu 05 leva diretamente ao Menu 15",
                  (bcd_pac == bcd_menu(15)));
        enviar_hash();
        verificar("T2.7 - Tecla '#' no Menu 15 cancela saida e volta ao Menu 00",
                  (bcd_pac == bcd_menu(0)));

        // TESTE 3: Menu 01 - Ativar / Desativar Bip (Seção 4.3)
        $display("\n--- [T3] Menu 01: Ativar / Desativar Bip ---");
        enviar_asterisco({{19{4'hF}}, 4'd1}); // Entra no Menu 01
        verificar("T3.1 - Entrou no Menu 01 (HEX5..4=01)", (bcd_pac == bcd_menu(1)));

        // Valores inválidos no Menu 01: N=0, digits[0]=2, digits[0]=9
        enviar_asterisco_vazio();
        enviar_asterisco({{19{4'hF}}, 4'd2});
        enviar_asterisco({{19{4'hF}}, 4'd9});
        verificar("T3.2 - Menu 01 ignora N=0 e digitos diferentes de 0 ou 1 (2, 9), ficando no 01",
                  (bcd_pac == bcd_menu(1) && data_setup_new.bip_status == 1'b1));

        // Desativa bip com "0 *"
        enviar_asterisco({{19{4'hF}}, 4'd0});
        verificar("T3.3 - Menu 01 com '0 *' desativa bip (bip_status=0) e volta ao Menu 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.bip_status == 1'b0));

        // Reativa bip usando "8 1 *" (usa digits[0] = 1)
        enviar_asterisco({{19{4'hF}}, 4'd1}); // Entra no Menu 01
        enviar_asterisco({{18{4'hF}}, 8'h81});
        verificar("T3.4 - Menu 01 usa digits[0] ('8 1 *' -> 1), ativa bip_status=1 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.bip_status == 1'b1));

        // TESTE 4: Menus 02 e 03 - Tempos com Saturação 5 a 60 s 
        $display("\n--- [T4] Menus 02 e 03: Tempo do Bip e Fechamento Automatico (5 a 60 s) ---");
        enviar_asterisco({{19{4'hF}}, 4'd2}); // Entra no Menu 02
        verificar("T4.1 - Entrou no Menu 02", (bcd_pac == bcd_menu(2)));

        // N=0 deve ser ignorado
        enviar_asterisco_vazio();
        verificar("T4.2 - Menu 02 ignora '*' vazio (N=0) e permanece no 02", (bcd_pac == bcd_menu(2)));

        // Abaixo de 5 ("2 *") -> vira 5
        enviar_asterisco({{19{4'hF}}, 4'd2});
        verificar("T4.3 - Menu 02 satura valor < 5 ('2 *' -> bip_time=5) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.bip_time == 6'd5));

        // Acima de 60 ("7 5 *") -> vira 60
        enviar_asterisco({{19{4'hF}}, 4'd2}); // Menu 02
        enviar_asterisco({{18{4'hF}}, 8'h75});
        verificar("T4.4 - Menu 02 satura valor > 60 ('7 5 *' -> bip_time=60) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.bip_time == 6'd60));

        // Valor dentro da faixa ("2 5 *") -> 25
        enviar_asterisco({{19{4'hF}}, 4'd2}); // Menu 02
        enviar_asterisco({{18{4'hF}}, 8'h25});
        verificar("T4.5 - Menu 02 salva valor nominal ('2 5 *' -> bip_time=25) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.bip_time == 6'd25));

        // Menu 03: testa limite inferior ("0 *"), superior ("9 9 *") e nominal ("1 2 *")
        enviar_asterisco({{19{4'hF}}, 4'd3}); // Menu 03
        enviar_asterisco({{19{4'hF}}, 4'd0});
        verificar("T4.6 - Menu 03 satura valor < 5 ('0 *' -> tranca_aut_time=5) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.tranca_aut_time == 6'd5));

        enviar_asterisco({{19{4'hF}}, 4'd3}); // Menu 03
        enviar_asterisco({{18{4'hF}}, 8'h12});
        verificar("T4.7 - Menu 03 salva valor nominal ('1 2 *' -> tranca_aut_time=12) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.tranca_aut_time == 6'd12));

        // TESTE 5: Menus 04 a 13 - Cadastro de Senhas (4 a 12 dígitos)
        $display("\n--- [T5] Menus 04 a 13: Senhas Master, Usuarios 1..8 e Visitante ---");
        enviar_asterisco({{19{4'hF}}, 4'd4}); // Entra no Menu 04 (Master)
        verificar("T5.1 - Entrou no Menu 04 (Senha Master)", (bcd_pac == bcd_menu(4)));

        // Senha com menos de 4 dígitos (N=3: "1 2 3 *") deve ser descartada e continuar no Menu 04
        enviar_asterisco_vazio();
        enviar_asterisco({{17{4'hF}}, 12'h123});
        verificar("T5.2 - Menu 04 descarta senha com N < 4 ('1 2 3 *') e permanece no Menu 04",
                  (bcd_pac == bcd_menu(4) && data_setup_new.senha_master == 48'hFFFF_FFFF_1234));

        // Senha Master de 6 dígitos ("6 5 4 3 2 1 *")
        enviar_asterisco({{14{4'hF}}, 24'h654321});
        verificar("T5.3 - Menu 04 salva senha de 6 digitos alinhada a direita (FFFFFF654321) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_master == 48'hFFFF_FF65_4321));

        // Menu 05 (Usuário 1) com 4 dígitos ("1 1 1 1 *")
        enviar_asterisco({{19{4'hF}}, 4'd5});
        enviar_asterisco({{16{4'hF}}, 16'h1111});
        verificar("T5.4 - Menu 05 salva senha_usuario[1] = FFFFFFFF1111 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[1] == 48'hFFFF_FFFF_1111));

        // Menu 12 (Usuário 8) com 12 dígitos exatos ("1 2 3 4 5 6 7 8 9 0 1 2 *")
        enviar_asterisco({{18{4'hF}}, 8'h12});
        enviar_asterisco({{8{4'hF}}, 48'h1234_5678_9012});
        verificar("T5.5 - Menu 12 salva senha_usuario[8] de 12 digitos (123456789012) e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[8] == 48'h1234_5678_9012));

        // Menu 08 (Usuário 4): simula Timeout (20xE) após digitação parcial -> continua no Menu 08
        enviar_asterisco({{19{4'hF}}, 4'd8});
        digitos_value = {{16{4'hF}}, 16'h1235}; // Usuário digitou 1235 sem apertar '*'
        esperar_ciclos(2);
        enviar_pulso_evento({20{4'hE}});        // Teclado mandou Timeout (20xE)
        verificar("T5.6 - Timeout (20xE) no Menu 08 descarta digitacao parcial e mantem no Menu 08",
                  (bcd_pac == bcd_menu(8) && data_setup_new.senha_usuario[4] == SENHA_VAZIA));

        // Abandona o Menu 08 com '#' -> vai ao Menu 15, depois '#' -> volta ao Menu 00
        enviar_hash();
        enviar_hash();
        verificar("T5.7 - Abandonou Menu 08 com '# -> #' voltando ao Menu 00 sem alterar usuario 4",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[4] == SENHA_VAZIA));

        // TESTE 6: Menu 14 - Usos do Visitante e Flag visitante_recarga
        $display("\n--- [T6] Menu 14: Usos do Visitante e Flag visitante_recarga ---");
        enviar_asterisco({{18{4'hF}}, 8'h14}); // Entra no Menu 14
        verificar("T6.1 - Entrou no Menu 14", (bcd_pac == bcd_menu(14)));

        enviar_asterisco_vazio(); // N=0 deve ser ignorado
        verificar("T6.2 - Menu 14 ignora '*' vazio (N=0) e permanece no 14",
                  (bcd_pac == bcd_menu(14) && data_setup_new.visitante_recarga == 1'b0));

        enviar_asterisco({{19{4'hF}}, 4'd7}); // Define 7 usos
        verificar("T6.3 - Menu 14 com '7 *' define visitante_usos=7, visitante_recarga=1 e volta ao 00",
                  (bcd_pac == bcd_menu(0) &&
                   data_setup_new.visitante_usos    == 4'd7 &&
                   data_setup_new.visitante_recarga == 1'b1));

        // TESTE 7: Saída pelo Menu 15 e Handshake de 3 Ciclos (Seção 4.4 / Fig 12)
        $display("\n--- [T7] Saida pelo Menu 15 e Handshake em 3 Ciclos (Secao 4.4) ---");
        enviar_hash(); // Do Menu 00 vai ao Menu 15
        verificar("T7.1 - No Menu 15 aguardando confirmacao de saida", (bcd_pac == bcd_menu(15)));

        enviar_asterisco_vazio(); // '*' no Menu 15 dispara a saída
        verificar_e_concluir_handshake("T7.2");

        // TESTE 8: Exemplo de Sessão Completa da Seção 4.5 do PDF (Passos 1 a 12)
        $display("\n--- [T8] Exemplo Oficial da Secao 4.5 do PDF (Passos 1 a 12) ---");
        // Primeiro aplica um Reset Total (>= 10000 ciclos) para partir do padrão de fábrica limpo
        rst = 1'b1;
        esperar_ciclos(10005);
        rst = 1'b0;
        esperar_ciclos(1);

        // Passo 1: (master autenticada) -> setup_on = 1, Menu 00
        iniciar_sessao_setup();
        verificar("T8.01 - Passo 1 (Secao 4.5): setup_on=1 inicia no Menu 00",
                  (bcd_pac == bcd_menu(0) && display_en == 1'b1));

        // Passo 2: "2 *" -> 00 -> 02
        enviar_asterisco({{19{4'hF}}, 4'd2});
        verificar("T8.02 - Passo 2 (Secao 4.5): '2 *' vai para o Menu 02",
                  (bcd_pac == bcd_menu(2)));

        // Passo 3: "8 *" -> 02 -> 00 (bip_time = 8)
        enviar_asterisco({{19{4'hF}}, 4'd8});
        verificar("T8.03 - Passo 3 (Secao 4.5): '8 *' salva bip_time=8 e volta ao Menu 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.bip_time == 6'd8));

        // Passo 4: "3 *" -> 00 -> 03
        enviar_asterisco({{19{4'hF}}, 4'd3});
        verificar("T8.04 - Passo 4 (Secao 4.5): '3 *' vai para o Menu 03",
                  (bcd_pac == bcd_menu(3)));

        // Passo 5: "9 9 *" -> 03 -> 00 (tranca_aut_time = 60, limite)
        enviar_asterisco({{18{4'hF}}, 8'h99});
        verificar("T8.05 - Passo 5 (Secao 4.5): '9 9 *' limita tranca_aut_time=60 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.tranca_aut_time == 6'd60));

        // Passo 6: "1 1 *" -> 00 -> 11 (menu do usuário 7)
        enviar_asterisco({{18{4'hF}}, 8'h11});
        verificar("T8.06 - Passo 6 (Secao 4.5): '1 1 *' vai para o Menu 11 (usuario 7)",
                  (bcd_pac == bcd_menu(11)));

        // Passo 7: "1 2 3 *" -> N = 3: descartado; continua no 11
        enviar_asterisco({{17{4'hF}}, 12'h123});
        verificar("T8.07 - Passo 7 (Secao 4.5): '1 2 3 *' (N=3) descartado e continua no Menu 11",
                  (bcd_pac == bcd_menu(11) && data_setup_new.senha_usuario[7] == SENHA_VAZIA));

        // Passo 8: "1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 *" -> 11 -> 00 (N = 15: salva 456789012345)
        enviar_asterisco({{5{4'hF}}, 60'h123_4567_8901_2345});
        verificar("T8.08 - Passo 8 (Secao 4.5): N=15 salva os 12 ultimos (456789012345) no usuario 7",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[7] == 48'h4567_8901_2345));

        // Passo 9: "1 3 *" depois "4 3 2 1 *" -> 00 -> 13 -> 00 (senha do visitante = 4321)
        enviar_asterisco({{18{4'hF}}, 8'h13});
        enviar_asterisco({{16{4'hF}}, 16'h4321});
        verificar("T8.09 - Passo 9 (Secao 4.5): Menu 13 salva senha_visitante=FFFFFFFF4321 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_visitante == 48'hFFFF_FFFF_4321));

        // Passo 10: "1 4 *" depois "3 *" -> 00 -> 14 -> 00 (visitante_usos = 3; recarga = 1)
        enviar_asterisco({{18{4'hF}}, 8'h14});
        enviar_asterisco({{19{4'hF}}, 4'd3});
        verificar("T8.10 - Passo 10 (Secao 4.5): Menu 14 salva visitante_usos=3 e visitante_recarga=1",
                  (bcd_pac == bcd_menu(0) &&
                   data_setup_new.visitante_usos    == 4'd3 &&
                   data_setup_new.visitante_recarga == 1'b1));

        // Passo 11: "#" -> 00 -> 15
        enviar_hash();
        verificar("T8.11 - Passo 11 (Secao 4.5): '#' leva do Menu 00 ao Menu 15",
                  (bcd_pac == bcd_menu(15)));

        // Passo 12: "*" -> 15 -> data_setup_ok = 1 -> Operacional copia -> setup_on = 0
        enviar_asterisco_vazio();
        verificar_e_concluir_handshake("T8.12 - Passo 12 (Secao 4.5)");

       
        // TESTE 9: Limpeza de visitante_recarga na Entrada e Inatividade (60.000 ciclos)
        $display("\n--- [T9] Limpeza de visitante_recarga e Timeout de Inatividade (60.000 ciclos) ---");
        iniciar_sessao_setup();
        verificar("T9.1 - Nova subida de setup_on zera automaticamente visitante_recarga=0",
                  (data_setup_new.visitante_recarga == 1'b0 && bcd_pac == bcd_menu(0)));

        // Altera bip_time para 18s no Menu 02 (confirmado com '*')
        enviar_asterisco({{19{4'hF}}, 4'd2});
        enviar_asterisco({{18{4'hF}}, 8'h18});
        verificar("T9.2 - Alterou bip_time=18 com '*' no Menu 02",
                  (data_setup_new.bip_time == 6'd18 && bcd_pac == bcd_menu(0)));

        // Entra no Menu 03 e digita '4' sem confirmar com '*' (este '4' é o último toque real!)
        enviar_asterisco({{19{4'hF}}, 4'd3});
        digitos_value = {{19{4'hF}}, 4'd4}; // Mudança em digitos_value no ciclo atual
        esperar_ciclos(1);                  // Borda E0: houve_toque=1 -> zera cont_inatividade=0

        // Passam 4999 ciclos e no 5000º ciclo chega o Timeout 20xE do teclado
        // (O Timeout 20xE e o retorno a 20xF NÃO são toque e NÃO reiniciam os 60.000 ciclos!)
        esperar_ciclos(4999);
        enviar_pulso_evento({20{4'hE}});    // Borda E5000: pulso 20xE (total = 5000 ciclos desde o toque)

        // Espera mais 54.999 ciclos (total = 59.999 ciclos sem toque): ainda deve estar ativo!
        esperar_ciclos(54999);
        verificar("T9.3 - Apos 59.999 ciclos sem toque (mesmo com 20xE no meio), Setup ainda esta ativo",
                  (data_setup_ok == 1'b0 && display_en == 1'b1 && bcd_pac == bcd_menu(3)));

        // Mais 1 ciclo (60.000º ciclo sem toque): deve disparar data_setup_ok=1 e sair salvando!
        esperar_ciclos(1);
        verificar("T9.4 - No 60.000o ciclo sem toque, Setup encerra com data_setup_ok=1 preservando bip_time=18",
                  (data_setup_ok == 1'b1 &&
                   display_en    == 1'b0 &&
                   data_setup_new.bip_time        == 6'd18 &&
                   data_setup_new.tranca_aut_time == 6'd60)); // o '4' sem '*' no Menu 03 foi descartado!
        verificar_e_concluir_handshake("T9.5");

        // TESTE 10: Reset Durante Sessão Aberta (backup_reg) e 3 Níveis de Reset
        $display("\n--- [T10] Reset Durante Sessao Aberta e os 3 Niveis de Reset (Secao 2.4) ---");

        // --- T10.1: Reset de Estados (< 5000 ciclos) COM sessão aberta ---
        // Abre sessão, muda bip_time para 45 e senha_master para 9999, mas sofre rst antes de sair!
        iniciar_sessao_setup();
        enviar_asterisco({{19{4'hF}}, 4'd2});
        enviar_asterisco({{18{4'hF}}, 8'h45}); // Mudou bip_time de 18 para 45 durante a sessão
        enviar_asterisco({{19{4'hF}}, 4'd4});
        enviar_asterisco({{16{4'hF}}, 16'h9999}); // Mudou master de 1234 para 9999 durante a sessão
        verificar("T10.1a - Durante a sessao aberta, bip_time=45 e master=9999 foram alterados na copia",
                  (data_setup_new.bip_time == 6'd45 && data_setup_new.senha_master == 48'hFFFF_FFFF_9999));

        // Chega rst = 1 por 500 ciclos (< 5000 ciclos) e o Operacional zera setup_on = 0 durante o rst
        rst      = 1'b1;
        setup_on = 1'b0;
        esperar_ciclos(500);
        verificar("T10.1b - Enquanto rst=1: display_en=0 e data_setup_ok=0",
                  (display_en == 1'b0 && data_setup_ok == 1'b0));

        // Solta o rst = 0: no 1º ciclo após a soltura, deve restaurar o backup_reg!
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T10.1c - Na soltura de rst (<5000 ciclos) com sessao aberta: descarta sessao e restaura backup_reg (bip_time=18, master=1234)",
                  (data_setup_new.bip_time        == 6'd18 &&
                   data_setup_new.senha_master    == 48'hFFFF_FFFF_1234 &&
                   data_setup_new.senha_usuario[7]== 48'h4567_8901_2345 &&
                   data_setup_new.senha_visitante == 48'hFFFF_FFFF_4321 &&
                   data_setup_new.visitante_usos  == 4'd3));

        // --- T10.2: Reset de Estados no limite superior (4999 ciclos) fora de sessão ---
        rst = 1'b1;
        esperar_ciclos(4999);
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T10.2 - Reset de 4999 ciclos (Reset de Estados): preserva todas as senhas e parametros",
                  (data_setup_new.bip_time        == 6'd18 &&
                   data_setup_new.senha_usuario[7]== 48'h4567_8901_2345 &&
                   data_setup_new.senha_visitante == 48'hFFFF_FFFF_4321 &&
                   data_setup_new.visitante_usos  == 4'd3));

        // --- T10.3: Reset Parcial (5000 a 9999 ciclos -> testando com 5000 ciclos) ---
        rst = 1'b1;
        esperar_ciclos(5000);
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T10.3 - Reset de 5000 ciclos (Reset Parcial): limpa usuarios 1..8, visitante e usos=0, mas preserva master e tempos",
                  (data_setup_new.senha_master      == 48'hFFFF_FFFF_1234 &&
                   data_setup_new.bip_time          == 6'd18 &&
                   data_setup_new.tranca_aut_time   == 6'd60 &&
                   data_setup_new.bip_status        == 1'b1 &&
                   data_setup_new.senha_usuario     == {8{SENHA_VAZIA}} &&
                   data_setup_new.senha_visitante   == SENHA_VAZIA &&
                   data_setup_new.visitante_usos    == 4'd0 &&
                   data_setup_new.visitante_recarga == 1'b0));

        // --- T10.4: Reset Total (>= 10000 ciclos -> testando saturação com 12000 ciclos) ---
        rst = 1'b1;
        esperar_ciclos(12000);
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T10.4 - Reset de 12000 ciclos (Reset Total >=10000): restaura SETUP_DEFAULT de fabrica completo",
                  (data_setup_new == SETUP_DEFAULT &&
                   data_setup_new.bip_time        == 6'd5 &&
                   data_setup_new.tranca_aut_time == 6'd5 &&
                   data_setup_new.senha_master    == 48'hFFFF_FFFF_1234));

        // TESTE 11: Casos de Borda Extras do PDF (Menus 06..10, Menu 14/15,
        //Inatividade com A+n/Letras e Fronteiras 9999/10000 de Reset)
        $display("\n--- [T11] Casos de Borda Extras do PDF (Menus 06..10, Menu 14/15 e Fronteiras de Reset) ---");
        iniciar_sessao_setup();

        // --- T11.1: Cadastro individual dos usuários 2 a 6 (Menus 06 a 10) ---
        enviar_asterisco({{19{4'hF}}, 4'd6});
        enviar_asterisco({{16{4'hF}}, 16'h2222});
        verificar("T11.1a - Menu 06 salva senha_usuario[2] = FFFFFFFF2222 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[2] == 48'hFFFF_FFFF_2222));

        enviar_asterisco({{19{4'hF}}, 4'd7});
        enviar_asterisco({{16{4'hF}}, 16'h3333});
        verificar("T11.1b - Menu 07 salva senha_usuario[3] = FFFFFFFF3333 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[3] == 48'hFFFF_FFFF_3333));

        enviar_asterisco({{19{4'hF}}, 4'd8});
        enviar_asterisco({{16{4'hF}}, 16'h4444});
        verificar("T11.1c - Menu 08 salva senha_usuario[4] = FFFFFFFF4444 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[4] == 48'hFFFF_FFFF_4444));

        enviar_asterisco({{19{4'hF}}, 4'd9});
        enviar_asterisco({{16{4'hF}}, 16'h5555});
        verificar("T11.1d - Menu 09 salva senha_usuario[5] = FFFFFFFF5555 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[5] == 48'hFFFF_FFFF_5555));

        enviar_asterisco({{18{4'hF}}, 8'h10});
        enviar_asterisco({{16{4'hF}}, 16'h6666});
        verificar("T11.1e - Menu 10 salva senha_usuario[6] = FFFFFFFF6666 e volta ao 00",
                  (bcd_pac == bcd_menu(0) && data_setup_new.senha_usuario[6] == 48'hFFFF_FFFF_6666));

        // Configura também bip_time=30 e senha_master=8888 nesta sessão para usar como base no T11.5
        enviar_asterisco({{19{4'hF}}, 4'd2});
        enviar_asterisco({{18{4'hF}}, 8'h30});
        enviar_asterisco({{19{4'hF}}, 4'd4});
        enviar_asterisco({{16{4'hF}}, 16'h8888});

        // --- T11.2: Menu 14 com múltiplos dígitos ('9 5 *' -> usa digits[0]=5) e com '0 *' ---
        enviar_asterisco({{18{4'hF}}, 8'h14});
        enviar_asterisco({{18{4'hF}}, 8'h95});
        verificar("T11.2a - Menu 14 com '9 5 *' usa apenas digits[0]=5 e ativa visitante_recarga=1",
                  (bcd_pac == bcd_menu(0) &&
                   data_setup_new.visitante_usos    == 4'd5 &&
                   data_setup_new.visitante_recarga == 1'b1));

        enviar_asterisco({{18{4'hF}}, 8'h14});
        enviar_asterisco({{19{4'hF}}, 4'd0});
        verificar("T11.2b - Menu 14 com '0 *' desativa visitante (usos=0) mantendo visitante_recarga=1",
                  (bcd_pac == bcd_menu(0) &&
                   data_setup_new.visitante_usos    == 4'd0 &&
                   data_setup_new.visitante_recarga == 1'b1));

        // --- T11.3: Reinício dos 60.000 ciclos de inatividade por eventos A+n e Letras ---
        esperar_ciclos(50000);
        enviar_pulso_evento({{18{4'hF}}, 8'hA0}); // Evento A+0 aos 50s -> deve zerar cont_inatividade!
        esperar_ciclos(50000);                    // +50s (100s totais, mas só 50s desde o A+0)
        verificar("T11.3a - Evento A+0 reinicia cont_inatividade (Setup continua ativo no Menu 00)",
                  (display_en == 1'b1 && data_setup_ok == 1'b0 && bcd_pac == bcd_menu(0)));

        enviar_pulso_evento({{19{4'hF}}, 4'hC});  // Evento Letra C -> deve zerar cont_inatividade de novo!
        esperar_ciclos(50000);                    // +50s
        verificar("T11.3b - Evento Letra C reinicia cont_inatividade (Setup continua ativo no Menu 00)",
                  (display_en == 1'b1 && data_setup_ok == 1'b0 && bcd_pac == bcd_menu(0)));

        // --- T11.4: Saída no Menu 15 usando '*' COM dígitos antes ('1 2 3 *') ---
        enviar_hash(); // Vai ao Menu 15
        enviar_asterisco({{17{4'hF}}, 12'h123}); // '1 2 3 *' no Menu 15
        verificar_e_concluir_handshake("T11.4 - Menu 15 com digitos ('1 2 3 *')");

        // --- T11.5: Reset Parcial (fronteira 9999 ciclos) COM sessão aberta e Reset Total (fronteira 10000 ciclos) ---
        iniciar_sessao_setup();
        enviar_asterisco({{19{4'hF}}, 4'd2});
        enviar_asterisco({{18{4'hF}}, 8'h55});    // Muda bip_time p/ 55 na sessão aberta (backup era 30)
        enviar_asterisco({{19{4'hF}}, 4'd4});
        enviar_asterisco({{16{4'hF}}, 16'h7777}); // Muda master p/ 7777 na sessão aberta (backup era 8888)

        // Aplica Reset Parcial no limite superior exato (9999 ciclos) durante a sessão aberta
        rst      = 1'b1;
        setup_on = 1'b0;
        esperar_ciclos(9999);
        rst      = 1'b0;
        esperar_ciclos(1);
        verificar("T11.5a - Reset Parcial (9999 ciclos) em sessao aberta: restaura backup de master(8888)/bip_time(30) e limpa usuarios",
                  (data_setup_new.senha_master      == 48'hFFFF_FFFF_8888 &&
                   data_setup_new.bip_time          == 6'd30 &&
                   data_setup_new.senha_usuario     == {8{SENHA_VAZIA}} &&
                   data_setup_new.senha_visitante   == SENHA_VAZIA &&
                   data_setup_new.visitante_usos    == 4'd0 &&
                   data_setup_new.visitante_recarga == 1'b0));

        // Aplica Reset Total no limite inferior exato (10000 ciclos)
        rst = 1'b1;
        esperar_ciclos(10000);
        rst = 1'b0;
        esperar_ciclos(1);
        verificar("T11.5b - Reset Total na fronteira exata (10000 ciclos): restaura SETUP_DEFAULT",
                  (data_setup_new == SETUP_DEFAULT &&
                   data_setup_new.senha_master == 48'hFFFF_FFFF_1234 &&
                   data_setup_new.bip_time     == 6'd5));
      
// RESUMO FINAL
        $display("\n=========================================================================");
        $display(" FIM DA SIMULACAO | Sucessos: %0d | Falhas: %0d", testes_ok, erros);
        if (erros == 0)
            $display(" RESULTADO: MODULO SETUP 100%% APROVADO EM TODOS OS TESTES!");
        else
            $display(" RESULTADO: ENCONTRADAS %0d FALHAS. VERIFIQUE O LOG ACIMA.", erros);
        $display("=========================================================================");
        $finish;
    end

endmodule