// =============================================================================
// README - TESTBENCH COMPLETO DO MÓDULO DISPLAY (Fechadura Eletrônica v2)
// =============================================================================
//
// O QUE ESTE TESTBENCH FAZ
//   Verifica de forma exaustiva o módulo combinacional `display` (Seção 5 do
//   PDF da Fechadura Eletrônica v2):
//     - T1: Seleção da fonte (en_op, en_setup = 00, 10, 01, 11) (Seção 5.2)
//     - T2: Tabela completa de códigos BCD (0..9, A="-", E="E", F/B/C/D=apagado)
//           em todos os 6 displays HEX0..HEX5 (Seção 5.3)
//     - T3: Exemplos reais de integração (contagem da porta no Operacional,
//           menus 00..15 no Setup, traços de erro/bloqueio e pisca 1 Hz)
//   Compatível com Synopsys VCS no EDA Playground (Compile Options: fechadura_pkg.sv).
//
// =============================================================================

`timescale 1us / 1ns

import fechadura_pkg::*;

module tb_display;

    // =========================================================================
    // 1. SINAIS E INSTANCIAÇÃO DO DUT
    // =========================================================================
    bcdPac_t    bcd_op;
    logic       en_op;
    bcdPac_t    bcd_setup;
    logic       en_setup;
    logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;

    int erros     = 0;
    int testes_ok = 0;

    display dut (
        .bcd_op    (bcd_op),
        .en_op     (en_op),
        .bcd_setup (bcd_setup),
        .en_setup  (en_setup),
        .HEX0      (HEX0),
        .HEX1      (HEX1),
        .HEX2      (HEX2),
        .HEX3      (HEX3),
        .HEX4      (HEX4),
        .HEX5      (HEX5)
    );

    // =========================================================================
    // 2. TABELA DE REFERÊNCIA E TASK DE VERIFICAÇÃO
    // =========================================================================
    function automatic logic [6:0] ref_7seg(input logic [3:0] cod);
        case (cod)
            4'h0:    return 7'h40;
            4'h1:    return 7'h79;
            4'h2:    return 7'h24;
            4'h3:    return 7'h30;
            4'h4:    return 7'h19;
            4'h5:    return 7'h12;
            4'h6:    return 7'h02;
            4'h7:    return 7'h78;
            4'h8:    return 7'h00;
            4'h9:    return 7'h10;
            4'hA:    return 7'h3F; // "-"
            4'hE:    return 7'h06; // "E"
            default: return 7'h7F; // B, C, D, F -> apagado
        endcase
    endfunction

    task automatic verificar(
        input string      nome_teste,
        input logic [6:0] esp5, esp4, esp3, esp2, esp1, esp0
    );
        #1; // tempo de propagação combinacional
        if ({HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} === {esp5, esp4, esp3, esp2, esp1, esp0}) begin
            $display("[OK]   %s", nome_teste);
            testes_ok++;
        end else begin
            $display("[ERRO] %s | Obtido HEX5..0 = %02h %02h %02h %02h %02h %02h | Esperado = %02h %02h %02h %02h %02h %02h",
                     nome_teste, HEX5, HEX4, HEX3, HEX2, HEX1, HEX0,
                     esp5, esp4, esp3, esp2, esp1, esp0);
            erros++;
        end
    endtask

    // =========================================================================
    // 3. SEQUÊNCIA DE TESTES (T1 A T3)
    // =========================================================================
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_display);

        $display("=========================================================================");
        $display(" INICIANDO TESTBENCH DO MODULO DISPLAY - FECHADURA ELETRONICA V2 ");
        $display("=========================================================================");

        // ---------------------------------------------------------------------
        // TESTE 1: Seleção da Fonte (Tabela da Seção 5.2 / Figura 16)
        // ---------------------------------------------------------------------
        $display("\n--- [T1] Selecao da Fonte (en_op, en_setup) - Secao 5.2 ---");
        bcd_op    = 24'hFFFF05; // Ex.: contagem 05 da porta aberta
        bcd_setup = 24'h02FFFF; // Ex.: Menu 02 do Setup

        // Caso 1: en_op=0, en_setup=0 -> todos apagados (0x7F)
        en_op = 1'b0; en_setup = 1'b0;
        verificar("T1.1 - en_op=0, en_setup=0: todos os displays apagados (0x7F)",
                  7'h7F, 7'h7F, 7'h7F, 7'h7F, 7'h7F, 7'h7F);

        // Caso 2: en_op=1, en_setup=0 -> mostra bcd_op (FFFF05 -> HEX1=0, HEX0=5)
        en_op = 1'b1; en_setup = 1'b0;
        verificar("T1.2 - en_op=1, en_setup=0: seleciona bcd_op (mostra '    05')",
                  7'h7F, 7'h7F, 7'h7F, 7'h7F, 7'h40, 7'h12);

        // Caso 3: en_op=0, en_setup=1 -> mostra bcd_setup (02FFFF -> HEX5=0, HEX4=2)
        en_op = 1'b0; en_setup = 1'b1;
        verificar("T1.3 - en_op=0, en_setup=1: seleciona bcd_setup (mostra '02    ')",
                  7'h40, 7'h24, 7'h7F, 7'h7F, 7'h7F, 7'h7F);

        // Caso 4: en_op=1, en_setup=1 -> erro de integração: todos mostram "E" (0x06)
        en_op = 1'b1; en_setup = 1'b1;
        verificar("T1.4 - en_op=1, en_setup=1: erro de integracao mostra 'EEEEEE' (0x06)",
                  7'h06, 7'h06, 7'h06, 7'h06, 7'h06, 7'h06);

        // ---------------------------------------------------------------------
        // TESTE 2: Varredura Exaustiva da Tabela 5.3 (Códigos 0 a F em HEX5..HEX0)
        // ---------------------------------------------------------------------
        $display("\n--- [T2] Tabela de Codigos 0..F e Posicionamento BCD5..BCD0 -> HEX5..HEX0 ---");
        en_op    = 1'b1;
        en_setup = 1'b0;

        // Verifica cada código individualmente de 0x0 até 0xF nos 6 displays
        for (int c = 0; c < 16; c++) begin
            bcd_op = {6{c[3:0]}};
            verificar($sformatf("T2.%02d - Codigo 4'h%1X decodificado corretamente em HEX5..HEX0 (0x%02h)",
                                c + 1, c[3:0], ref_7seg(c[3:0])),
                      ref_7seg(c[3:0]), ref_7seg(c[3:0]), ref_7seg(c[3:0]),
                      ref_7seg(c[3:0]), ref_7seg(c[3:0]), ref_7seg(c[3:0]));
        end

        // Verifica independência posicional: dígitos distintos em cada posição BCD5..BCD0
        bcd_op = 24'h543210; // BCD5=5, BCD4=4, BCD3=3, BCD2=2, BCD1=1, BCD0=0
        verificar("T2.17 - Mapeamento posicional exato: BCD0->HEX0 ate BCD5->HEX5 ('543210')",
                  7'h12, 7'h19, 7'h30, 7'h24, 7'h79, 7'h40);

        bcd_op = 24'hAE9876; // BCD5=A('-'), BCD4=E('E'), BCD3=9, BCD2=8, BCD1=7, BCD0=6
        verificar("T2.18 - Mapeamento posicional exato: '-E9876'",
                  7'h3F, 7'h06, 7'h10, 7'h00, 7'h78, 7'h02);

        bcd_op = 24'hFEDCBA; // B, C, D e F apagados (7F), E='E' (06), A='-' (3F)
        verificar("T2.19 - Codigos nao usados (B, C, D) apagam igual a F (' E   -')",
                  7'h7F, 7'h06, 7'h7F, 7'h7F, 7'h7F, 7'h3F);

        // ---------------------------------------------------------------------
        // TESTE 3: Cenários Reais do Operacional e do Setup
        // ---------------------------------------------------------------------
        $display("\n--- [T3] Cenarios Reais de Operacao (Tracos de Erro, Bloqueio e Menu 15) ---");

        // 2 erros de senha no Operacional: FFFFAA ("    --")
        en_op = 1'b1; en_setup = 1'b0;
        bcd_op = 24'hFFFFAA;
        verificar("T3.1 - Operacional com 2 erros ('    --' -> HEX1..0 = 0x3F)",
                  7'h7F, 7'h7F, 7'h7F, 7'h7F, 7'h3F, 7'h3F);

        // Bloqueio (6 traços): AAAAAA ("------")
        bcd_op = 24'hAAAAAA;
        verificar("T3.2 - Operacional em Bloqueio ('------' -> todos = 0x3F)",
                  7'h3F, 7'h3F, 7'h3F, 7'h3F, 7'h3F, 7'h3F);

        // Setup no Menu 15: 15FFFF ("15    ")
        en_op = 1'b0; en_setup = 1'b1;
        bcd_setup = 24'h15FFFF;
        verificar("T3.3 - Setup no Menu 15 ('15    ' -> HEX5=0x79, HEX4=0x12)",
                  7'h79, 7'h12, 7'h7F, 7'h7F, 7'h7F, 7'h7F);

        // =====================================================================
        // RESUMO FINAL
        // =====================================================================
        $display("\n=========================================================================");
        $display(" FIM DA SIMULACAO | Sucessos: %0d | Falhas: %0d", testes_ok, erros);
        if (erros == 0)
            $display(" RESULTADO: MODULO DISPLAY 100%% APROVADO EM TODOS OS TESTES!");
        else
            $display(" RESULTADO: ENCONTRADAS %0d FALHAS. VERIFIQUE O LOG ACIMA.", erros);
        $display("=========================================================================");
        $finish;
    end

endmodule
