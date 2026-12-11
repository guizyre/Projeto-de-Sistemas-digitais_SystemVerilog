`timescale 1us / 1ns

import fechadura_pkg::*;

module display (
    input  bcdPac_t    bcd_op,    // do Operacional
    input  logic       en_op,     // display_en do Operacional
    input  bcdPac_t    bcd_setup, // do Setup
    input  logic       en_setup,  // display_en do Setup
    output logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);

    // =========================================================================
    // 1. FUNÇÃO DECODIFICADORA BCD -> 7 SEGMENTOS ATIVO EM 0 (Seção 5.3)
    //    HEXn[6:0] = {g, f, e, d, c, b, a} (0 = aceso, 1 = apagado)
    // =========================================================================
    function automatic logic [6:0] bcd_para_7seg(input logic [3:0] cod);
        case (cod)
            4'h0:      bcd_para_7seg = 7'h40; // "0"
            4'h1:      bcd_para_7seg = 7'h79; // "1"
            4'h2:      bcd_para_7seg = 7'h24; // "2"
            4'h3:      bcd_para_7seg = 7'h30; // "3"
            4'h4:      bcd_para_7seg = 7'h19; // "4"
            4'h5:      bcd_para_7seg = 7'h12; // "5"
            4'h6:      bcd_para_7seg = 7'h02; // "6"
            4'h7:      bcd_para_7seg = 7'h78; // "7"
            4'h8:      bcd_para_7seg = 7'h00; // "8"
            4'h9:      bcd_para_7seg = 7'h10; // "9"
            COD_TRACO: bcd_para_7seg = 7'h3F; // "-" (4'hA)
            COD_E:     bcd_para_7seg = 7'h06; // "E" (4'hE)
            default:   bcd_para_7seg = 7'h7F; // Apagado: F (COD_APAGA) e B, C, D
        endcase
    endfunction

    // =========================================================================
    // 2. SELEÇÃO DA FONTE E MAPEAMENTO PARA HEX0..HEX5 (Seção 5.2)
    // =========================================================================
    bcdPac_t bcd_sel;

    always_comb begin
        case ({en_op, en_setup})
            2'b10:   bcd_sel = bcd_op;         // Operacional ativo
            2'b01:   bcd_sel = bcd_setup;      // Setup ativo
            2'b11:   bcd_sel = {6{COD_E}};     // Erro de integração: todos "E"
            default: bcd_sel = {6{COD_APAGA}}; // 2'b00: todos apagados
        endcase

        HEX0 = bcd_para_7seg(bcd_sel.BCD0);
        HEX1 = bcd_para_7seg(bcd_sel.BCD1);
        HEX2 = bcd_para_7seg(bcd_sel.BCD2);
        HEX3 = bcd_para_7seg(bcd_sel.BCD3);
        HEX4 = bcd_para_7seg(bcd_sel.BCD4);
        HEX5 = bcd_para_7seg(bcd_sel.BCD5);
    end

endmodule
