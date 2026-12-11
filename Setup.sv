`timescale 1us / 1ns

import fechadura_pkg::*;

module setup (
    input  logic        clk,            // 1 kHz (1 ciclo = 1 ms)
    input  logic        rst,            // ativo em 1 (Seção 2.4)
    input  logic        setup_on,       // vem do Operacional
    input  digitosPac_t digitos_value,
    input  logic        digitos_valid,
    output logic        display_en,
    output bcdPac_t     bcd_pac,
    output setupPac_t   data_setup_new, // cópia de parâmetros do Setup
    output logic        data_setup_ok
);
  
    // 1. DEFINIÇÃO DOS ESTADOS DA FSM
   
    typedef enum logic [4:0] {
        MENU_00         = 5'd0,  // Qual menu? (1 a 15 + *)
        MENU_01         = 5'd1,  // Ativar bip (0 ou 1 + *)
        MENU_02         = 5'd2,  // Tempo do bip (5 a 60 s + *)
        MENU_03         = 5'd3,  // Tempo de fechamento automático (5 a 60 s + *)
        MENU_04         = 5'd4,  // Senha master (4 a 12 dígitos + *)
        MENU_05         = 5'd5,  // Senha usuário 1
        MENU_06         = 5'd6,  // Senha usuário 2
        MENU_07         = 5'd7,  // Senha usuário 3
        MENU_08         = 5'd8,  // Senha usuário 4
        MENU_09         = 5'd9,  // Senha usuário 5
        MENU_10         = 5'd10, // Senha usuário 6
        MENU_11         = 5'd11, // Senha usuário 7
        MENU_12         = 5'd12, // Senha usuário 8
        MENU_13         = 5'd13, // Senha do visitante (4 a 12 dígitos + *)
        MENU_14         = 5'd14, // Usos do visitante (0 a 9 + *)
        MENU_15         = 5'd15, // Confirmar saída (* = sai e salva, # = volta ao 00)
        PARADO          = 5'd16, // Setup inativo (setup_on == 0)
        SAIDA_HANDSHAKE = 5'd17  // Aguarda Operacional baixar setup_on = 0
    } estado_setup_t;

    estado_setup_t ESTADO = PARADO;

    // 2. REGISTRADORES DE PARÂMETROS E CONTROLE
    setupPac_t params_reg = SETUP_DEFAULT;
    setupPac_t backup_reg = SETUP_DEFAULT;
    setupPac_t base_rst;

    logic        sessao_aberta    = 1'b0;
    logic [13:0] cont_rst         = 14'd0; // Satura em 10000
    logic        setup_on_ant     = 1'b0;
    logic [15:0] cont_inatividade = 16'd0; // Conta até 60000 ciclos
    digitosPac_t digitos_ant      = '1;

    assign data_setup_new = params_reg;
    assign base_rst       = sessao_aberta ? backup_reg : params_reg;

    initial begin
        display_en    = 1'b0;
        data_setup_ok = 1'b0;
    end

    // 3. CLASSIFICADOR COMBINACIONAL DE EVENTOS E FORMATAÇÃO DE DADOS
    logic       ev_timeout;
    logic       ev_hash;
    logic       ev_perfil;
    logic       ev_letra;
    logic       ev_asterisco;
    logic       fim_digitos;    // Flag auxiliar para contagem contígua sintetizável
    logic [4:0] num_digitos;    // Quantidade N de dígitos 0-9 contíguos à direita
    logic [6:0] val_2dig;       // Valor decimal dos 2 últimos dígitos (0 a 99)
    logic [5:0] tempo_saturado; // Valor saturado entre 5 e 60
    logic       houve_toque;    // Detecta tecla pressionada (exceto 20xE)
    senhaPac_t  senha_formatada;// Senha alinhada à direita e preenchida com F à esquerda

    always_comb begin
        // Todos os eventos decididos no pulso de digitos_valid (Seção 4.3):
        ev_timeout   = digitos_valid && (digitos_value.digits == {20{4'hE}});
        ev_hash      = digitos_valid && (digitos_value.digits[19:2] == {18{4'hF}}) &&
                                        (digitos_value.digits[1] == 4'hA) && 
                                        (digitos_value.digits[0] == 4'hB);
        ev_perfil    = digitos_valid && (digitos_value.digits[19:2] == {18{4'hF}}) &&
                                        (digitos_value.digits[1] == 4'hA) && 
                                        (digitos_value.digits[0] <= 4'h9);
        ev_letra     = digitos_valid && (digitos_value.digits[19:1] == {19{4'hF}}) &&
                                        (digitos_value.digits[0] >= 4'hA) && 
                                        (digitos_value.digits[0] <= 4'hD);
        ev_asterisco = digitos_valid && !ev_timeout && !ev_hash && !ev_perfil && !ev_letra;

        // Conta dígitos 0-9 contíguos à direita antes do primeiro F ou letra (sem break para síntese):
        num_digitos = 5'd0;
        fim_digitos = 1'b0;
        for (int i = 0; i < 20; i++) begin
            if (!fim_digitos && (digitos_value.digits[i] <= 4'h9))
                num_digitos = num_digitos + 5'd1;
            else
                fim_digitos = 1'b1;
        end

        // Converte os últimos 1 ou 2 dígitos para decimal
        if (num_digitos == 5'd0)
            val_2dig = 7'd0;
        else if (num_digitos == 5'd1)
            val_2dig = {3'd0, digitos_value.digits[0]};
        else
            val_2dig = ({3'd0, digitos_value.digits[1]} * 7'd10) + {3'd0, digitos_value.digits[0]};

        // Saturação entre 5 e 60 segundos
        if (val_2dig < 7'd5)
            tempo_saturado = 6'd5;
        else if (val_2dig > 7'd60)
            tempo_saturado = 6'd60;
        else
            tempo_saturado = val_2dig[5:0];

        // Formatação rigorosa da senha: 4 a 12 dígitos com preenchimento com F à esquerda
        for (int i = 0; i < 12; i++) begin
            if (i < num_digitos)
                senha_formatada.digits[i] = digitos_value.digits[i];
            else
                senha_formatada.digits[i] = 4'hF;
        end

        // Detecção de toque para reiniciar inatividade (exclui 20xE e retorno a 20xF)
        houve_toque = (digitos_valid && !ev_timeout) ||
                      (!digitos_valid && (digitos_value != digitos_ant) &&
                       (digitos_value.digits != {20{4'hF}}) &&
                       (digitos_value.digits != {20{4'hE}}));
    end

// 4. FORMATAÇÃO DO DISPLAY (HEX5-HEX4 = Menu, HEX3-HEX0 = F)
    logic [3:0] num_menu_visivel;

    always_comb begin
        num_menu_visivel = ESTADO[3:0]; // Valor padrão fora do if (elimina o latch!)
        if (ESTADO <= MENU_15) begin
            bcd_pac.BCD5 = (num_menu_visivel >= 4'd10) ? 4'd1 : 4'd0;
            bcd_pac.BCD4 = (num_menu_visivel >= 4'd10) ? (num_menu_visivel - 4'd10) : num_menu_visivel;
            bcd_pac.BCD3 = COD_APAGA;
            bcd_pac.BCD2 = COD_APAGA;
            bcd_pac.BCD1 = COD_APAGA;
            bcd_pac.BCD0 = COD_APAGA;
        end else begin
            bcd_pac = {6{COD_APAGA}};
        end
    end
    // 5. MÁQUINA DE ESTADOS E CONTROLE DE RESET
    always @(posedge clk) begin
        
        // A. ENQUANTO RST == 1:
        if (rst) begin
            if (cont_rst < 14'd10000)
                cont_rst <= cont_rst + 14'd1;
            ESTADO           <= PARADO;
            display_en       <= 1'b0;
            data_setup_ok    <= 1'b0;
            cont_inatividade <= 16'd0;
            setup_on_ant     <= 1'b0;
            digitos_ant      <= '1;
        end 
        // B. NA SOLTURA DO RST (1º ciclo com rst == 0):
        else if (cont_rst > 14'd0) begin
            if (cont_rst < 14'd5000) begin
                // Reset de Estados (< 5000 ciclos): preserva parâmetros
                params_reg <= base_rst;
            end 
            else if (cont_rst < 14'd10000) begin
                // Reset Parcial (5000 a 9999 ciclos): limpa usuários e visitante
                params_reg.senha_master      <= base_rst.senha_master;
                params_reg.bip_status        <= base_rst.bip_status;
                params_reg.bip_time          <= base_rst.bip_time;
                params_reg.tranca_aut_time   <= base_rst.tranca_aut_time;
                params_reg.senha_usuario     <= {8{SENHA_VAZIA}};
                params_reg.senha_visitante   <= SENHA_VAZIA;
                params_reg.visitante_usos    <= 4'd0;
                params_reg.visitante_recarga <= 1'b0;
            end 
            else begin
                // Reset Total (>= 10000 ciclos): padrão de fábrica
                params_reg <= SETUP_DEFAULT;
            end
            sessao_aberta    <= 1'b0;
            cont_rst         <= 14'd0;
            ESTADO           <= PARADO;
            display_en       <= 1'b0;
            data_setup_ok    <= 1'b0;
            cont_inatividade <= 16'd0;
            setup_on_ant     <= 1'b0;
            digitos_ant      <= digitos_value;
        end 
        // C. OPERAÇÃO NORMAL:
        else begin
            setup_on_ant <= setup_on;
            digitos_ant  <= digitos_value;
            if (ESTADO <= MENU_15) begin
                if (!setup_on) begin
                    // Queda de setup_on: aborta
                    display_en       <= 1'b0;
                    data_setup_ok    <= 1'b0;
                    sessao_aberta    <= 1'b0;
                    cont_inatividade <= 16'd0;
                    ESTADO           <= PARADO;
                end 
                else if (!houve_toque && cont_inatividade >= 16'd59999) begin
                    // Inatividade de 60000 ciclos: salva o que foi confirmado e sai
                    data_setup_ok    <= 1'b1;
                    display_en       <= 1'b0;
                    cont_inatividade <= 16'd0;
                    ESTADO           <= SAIDA_HANDSHAKE;
                end 
                else begin
                    if (houve_toque)
                        cont_inatividade <= 16'd0;
                    else
                        cont_inatividade <= cont_inatividade + 16'd1;
                    case (ESTADO)
                        MENU_00: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos > 5'd0 && val_2dig >= 7'd1 && val_2dig <= 7'd15)
                                    ESTADO <= estado_setup_t'(val_2dig[4:0]);
                            end
                        end
                        MENU_01: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos > 5'd0 && digitos_value.digits[0] <= 4'd1) begin
                                    params_reg.bip_status <= digitos_value.digits[0][0];
                                    ESTADO                <= MENU_00;
                                end
                            end
                        end
                        MENU_02: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos > 5'd0) begin
                                    params_reg.bip_time <= tempo_saturado;
                                    ESTADO              <= MENU_00;
                                end
                            end
                        end
                        MENU_03: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos > 5'd0) begin
                                    params_reg.tranca_aut_time <= tempo_saturado;
                                    ESTADO                     <= MENU_00;
                                end
                            end
                        end
                        MENU_04: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos >= 5'd4) begin
                                    params_reg.senha_master <= senha_formatada;
                                    ESTADO                  <= MENU_00;
                                end
                            end
                        end
                        MENU_05, MENU_06, MENU_07, MENU_08,
                        MENU_09, MENU_10, MENU_11, MENU_12: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos >= 5'd4) begin
                                    params_reg.senha_usuario[ESTADO - 5'd4] <= senha_formatada;
                                    ESTADO                                  <= MENU_00;
                                end
                            end
                        end
                        MENU_13: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos >= 5'd4) begin
                                    params_reg.senha_visitante <= senha_formatada;
                                    ESTADO                     <= MENU_00;
                                end
                            end
                        end
                        MENU_14: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_15;
                            end else if (ev_asterisco) begin
                                if (num_digitos > 5'd0 && digitos_value.digits[0] <= 4'd9) begin
                                    params_reg.visitante_usos    <= digitos_value.digits[0];
                                    params_reg.visitante_recarga <= 1'b1;
                                    ESTADO                       <= MENU_00;
                                end
                            end
                        end
                        MENU_15: begin
                            if (ev_hash) begin
                                ESTADO <= MENU_00;
                            end else if (ev_asterisco) begin
                                data_setup_ok    <= 1'b1;
                                display_en       <= 1'b0;
                                cont_inatividade <= 16'd0;
                                ESTADO           <= SAIDA_HANDSHAKE;
                            end
                        end
                        default: ESTADO <= PARADO;
                    endcase
                end
            end 
            else begin
                case (ESTADO)
                    PARADO: begin
                        display_en       <= 1'b0;
                        data_setup_ok    <= 1'b0;
                        cont_inatividade <= 16'd0;
                        if (setup_on && !setup_on_ant) begin
                            backup_reg                   <= params_reg;
                            sessao_aberta                <= 1'b1;
                            params_reg.visitante_recarga <= 1'b0;
                            display_en                   <= 1'b1;
                            data_setup_ok                <= 1'b0;
                            cont_inatividade             <= 16'd0;
                            ESTADO                       <= MENU_00;
                        end
                    end
                    SAIDA_HANDSHAKE: begin
                        display_en    <= 1'b0;
                        sessao_aberta <= 1'b0;
                        if (!setup_on) begin
                            data_setup_ok <= 1'b0;
                            ESTADO        <= PARADO;
                        end
                    end
                    default: begin
                        display_en    <= 1'b0;
                        data_setup_ok <= 1'b0;
                        ESTADO        <= PARADO;
                    end
                endcase
            end
        end
    end
endmodule

