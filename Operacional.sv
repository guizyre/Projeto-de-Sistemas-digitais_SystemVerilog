`timescale 1us / 1ns

import fechadura_pkg::*;

module operacional (
    input  logic        clk,
    input  logic        rst,
    input  logic        sensor_contato, // 1 = porta fechada, 0 = aberta
    input  logic        botao_interno,
    input  logic        botao_bloqueio,
    input  logic        botao_config,
    input  setupPac_t   data_setup_new,
    input  logic        data_setup_ok,
    input  digitosPac_t digitos_value,
    input  logic        digitos_valid,
    output bcdPac_t     bcd_pac,
    output logic        teclado_en,
    output logic        display_en,
    output logic        setup_on,
    output logic        tranca,         // 1 = fechada, 0 = aberta
    output logic        bip
);

    // Estados da máquina principal e tipos de bip
    typedef enum logic [3:0] {
        REPOUSO             = 4'd0,
        PERFIL              = 4'd1,
        SENHA_ERRADA        = 4'd2,
        NAO_PERTURBE        = 4'd3,
        NAO_PERTURBE_PERFIL = 4'd4,
        BLOQUEIO            = 4'd5,
        LIBERACAO           = 4'd6,
        LIBERACAO_PERFIL    = 4'd7,
        TRANCA_ABERTA       = 4'd8,
        PORTA_ABERTA        = 4'd9,
        AUTENTICACAO        = 4'd10,
        AUTENTICACAO_PERFIL = 4'd11,
        AUTENTICACAO_ERRO   = 4'd12,
        SETUP_ATIVO         = 4'd13
    } estado_op_t;

    typedef enum logic [1:0] {
        BIP_NENHUM   = 2'd0,
        BIP_1_CURTO  = 2'd1,
        BIP_3_CURTOS = 2'd2,
        BIP_1_LONGO  = 2'd3
    } tipo_bip_t;

    estado_op_t ESTADO   = REPOUSO;
    tipo_bip_t  tipo_bip = BIP_NENHUM;

    // Sincronizador de 2 FFs e debounce de 100 ciclos; não zera no rst para saber se a porta está aberta
    logic       sens_ff1 = 1'b1, sens_sync = 1'b1, porta_fechada = 1'b1;
    logic       bint_ff1 = 1'b0, bint_sync = 1'b0, btn_int_deb   = 1'b0;
    logic       bblq_ff1 = 1'b0, bblq_sync = 1'b0, btn_blq_deb   = 1'b0;
    logic       bcfg_ff1 = 1'b0, bcfg_sync = 1'b0, btn_cfg_deb   = 1'b0;

    logic [6:0] cont_deb_sens = 7'd0;
    logic [6:0] cont_deb_bint = 7'd0;
    logic [6:0] cont_deb_bblq = 7'd0;
    logic [6:0] cont_deb_bcfg = 7'd0;

    logic       btn_int_ant = 1'b0;
    logic       btn_blq_ant = 1'b0;
    logic       btn_cfg_ant = 1'b0;

    logic       ev_btn_interno;
    logic       ev_btn_bloqueio_subida;
    logic       ev_btn_config;

    always @(posedge clk) begin
        sens_ff1 <= sensor_contato; sens_sync <= sens_ff1;
        bint_ff1 <= botao_interno;  bint_sync <= bint_ff1;
        bblq_ff1 <= botao_bloqueio; bblq_sync <= bblq_ff1;
        bcfg_ff1 <= botao_config;   bcfg_sync <= bcfg_ff1;

        if (sens_sync != porta_fechada) begin
            if (cont_deb_sens == 7'd99) begin
                porta_fechada <= sens_sync;
                cont_deb_sens <= 7'd0;
            end else begin
                cont_deb_sens <= cont_deb_sens + 7'd1;
            end
        end else begin
            cont_deb_sens <= 7'd0;
        end

        if (bint_sync != btn_int_deb) begin
            if (cont_deb_bint == 7'd99) begin
                btn_int_deb   <= bint_sync;
                cont_deb_bint <= 7'd0;
            end else begin
                cont_deb_bint <= cont_deb_bint + 7'd1;
            end
        end else begin
            cont_deb_bint <= 7'd0;
        end

        if (bblq_sync != btn_blq_deb) begin
            if (cont_deb_bblq == 7'd99) begin
                btn_blq_deb   <= bblq_sync;
                cont_deb_bblq <= 7'd0;
            end else begin
                cont_deb_bblq <= cont_deb_bblq + 7'd1;
            end
        end else begin
            cont_deb_bblq <= 7'd0;
        end

        if (bcfg_sync != btn_cfg_deb) begin
            if (cont_deb_bcfg == 7'd99) begin
                btn_cfg_deb   <= bcfg_sync;
                cont_deb_bcfg <= 7'd0;
            end else begin
                cont_deb_bcfg <= cont_deb_bcfg + 7'd1;
            end
        end else begin
            cont_deb_bcfg <= 7'd0;
        end
    end

    assign ev_btn_interno         = btn_int_deb && !btn_int_ant;
    assign ev_btn_bloqueio_subida = btn_blq_deb && !btn_blq_ant;
    assign ev_btn_config          = btn_cfg_deb && !btn_cfg_ant;

    // Parâmetros salvos, estado interno e contadores
    setupPac_t   params_op           = SETUP_DEFAULT;
    logic        nao_perturbe        = 1'b0;  // mantido em resets abaixo de 10000 ciclos
    logic [3:0]  cont_usos_visitante = 4'd0;  // só recarrega na saída do Setup quando visitante_recarga = 1
    logic [13:0] cont_rst            = 14'd0; // satura em 10000

    logic [3:0]  perfil_id           = 4'd0;
    logic [12:0] cont_janela_perfil  = 13'd0;

    logic [2:0]  erros               = 3'd0;
    logic [1:0]  nivel_bloqueio      = 2'd0;  // 1 = 5s, 2 = 10s, 3 = 20s
    logic [9:0]  cont_inop           = 10'd0;
    logic [15:0] cont_erros_60s      = 16'd0;
    logic [14:0] cont_bloqueio       = 15'd0;
    logic [13:0] cont_pisca          = 14'd0;
    logic [9:0]  fase_pisca          = 10'd0;
    logic [15:0] cont_desbloqueio    = 16'd0;
    digitosPac_t digitos_ant         = '1;

    logic        blq_valido          = 1'b0;
    logic [11:0] cont_btn_blq        = 12'd0;

    logic [5:0]  seg_tranca          = 6'd5;
    logic [9:0]  ms_tranca           = 10'd0;
    logic [5:0]  seg_restantes       = 6'd5;
    logic [9:0]  ms_sub              = 10'd0;

    logic [9:0]  cont_bip            = 10'd0;

    initial begin
        tranca   = 1'b1;
        setup_on = 1'b0;
    end

    // Classificação dos eventos do teclado e conferência da senha
    logic        ev_timeout;
    logic        ev_hash;
    logic        ev_perfil;
    logic        ev_letra;
    logic        ev_asterisco;
    logic        fim_digitos;
    logic [4:0]  num_digitos;
    logic        houve_toque;

    senhaPac_t   senha_alvo;
    logic        fim_senha;
    logic [3:0]  tam_senha;
    logic        match_pos;
    logic        senha_correta;
    logic        em_repouso_puro;
    logic        em_modo_porta_aberta;
    logic [14:0] limite_bloqueio;

    always_comb begin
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

        // Conta quantos dígitos numéricos contíguos vieram da direita para a esquerda
        num_digitos = 5'd0;
        fim_digitos = 1'b0;
        for (int i = 0; i < 20; i++) begin
            if (!fim_digitos && (digitos_value.digits[i] <= 4'h9))
                num_digitos = num_digitos + 5'd1;
            else
                fim_digitos = 1'b1;
        end

        // Toque real no teclado na liberação, ignorando timeout 20xE e limpeza 20xF
        houve_toque = (digitos_valid && !ev_timeout) ||
                      (!digitos_valid && (digitos_value != digitos_ant) &&
                       (digitos_value.digits != {20{4'hF}}) &&
                       (digitos_value.digits != {20{4'hE}}));

        if ((ESTADO == AUTENTICACAO) || (ESTADO == AUTENTICACAO_PERFIL) || (ESTADO == AUTENTICACAO_ERRO)) begin
            senha_alvo = params_op.senha_master;
        end else begin
            case (perfil_id)
                4'd0:    senha_alvo = params_op.senha_master;
                4'd1:    senha_alvo = params_op.senha_usuario[1];
                4'd2:    senha_alvo = params_op.senha_usuario[2];
                4'd3:    senha_alvo = params_op.senha_usuario[3];
                4'd4:    senha_alvo = params_op.senha_usuario[4];
                4'd5:    senha_alvo = params_op.senha_usuario[5];
                4'd6:    senha_alvo = params_op.senha_usuario[6];
                4'd7:    senha_alvo = params_op.senha_usuario[7];
                4'd8:    senha_alvo = params_op.senha_usuario[8];
                4'd9:    senha_alvo = params_op.senha_visitante;
                default: senha_alvo = SENHA_VAZIA;
            endcase
        end

        tam_senha = 4'd0;
        fim_senha = 1'b0;
        for (int i = 0; i < 12; i++) begin
            if (!fim_senha && (senha_alvo.digits[i] <= 4'h9))
                tam_senha = tam_senha + 4'd1;
            else
                fim_senha = 1'b1;
        end

        // Procura a senha seguida em qualquer posição dentro dos dígitos digitados
        senha_correta = 1'b0;
        match_pos     = 1'b0;
        if ((tam_senha > 4'd0) && (num_digitos >= {1'b0, tam_senha})) begin
            for (int offset = 0; offset <= 16; offset++) begin
                if ((offset + {28'd0, tam_senha}) <= {27'd0, num_digitos}) begin
                    match_pos = 1'b1;
                    for (int k = 0; k < 12; k++) begin
                        if ((k < {28'd0, tam_senha}) && ((offset + k) < 20)) begin
                            if (digitos_value.digits[offset + k] != senha_alvo.digits[k])
                                match_pos = 1'b0;
                        end
                    end
                    if (match_pos)
                        senha_correta = 1'b1;
                end
            end
        end

        em_repouso_puro = (ESTADO == REPOUSO) && tranca && porta_fechada && (erros == 3'd0);

        em_modo_porta_aberta = (ESTADO == PORTA_ABERTA)        ||
                               (ESTADO == AUTENTICACAO)        ||
                               (ESTADO == AUTENTICACAO_PERFIL) ||
                               (ESTADO == AUTENTICACAO_ERRO);

        case (nivel_bloqueio)
            2'd1:    limite_bloqueio = 15'd5000;
            2'd2:    limite_bloqueio = 15'd10000;
            default: limite_bloqueio = 15'd20000;
        endcase
    end

    // Saídas combinacionais de teclado_en, display e bip
    logic       bip_continuo_ativo;
    logic       bip_padrao_ativo;
    logic [3:0] dez_seg;
    logic [3:0] uni_seg;
    logic [5:0] resto_seg;

    always_comb begin
        if (seg_restantes >= 6'd60) begin
            dez_seg = 4'd6; resto_seg = seg_restantes - 6'd60;
        end else if (seg_restantes >= 6'd50) begin
            dez_seg = 4'd5; resto_seg = seg_restantes - 6'd50;
        end else if (seg_restantes >= 6'd40) begin
            dez_seg = 4'd4; resto_seg = seg_restantes - 6'd40;
        end else if (seg_restantes >= 6'd30) begin
            dez_seg = 4'd3; resto_seg = seg_restantes - 6'd30;
        end else if (seg_restantes >= 6'd20) begin
            dez_seg = 4'd2; resto_seg = seg_restantes - 6'd20;
        end else if (seg_restantes >= 6'd10) begin
            dez_seg = 4'd1; resto_seg = seg_restantes - 6'd10;
        end else begin
            dez_seg = 4'd0; resto_seg = seg_restantes;
        end
        uni_seg = resto_seg[3:0];

        if (rst)
            teclado_en = 1'b1;
        else if ((ESTADO == SENHA_ERRADA) || (ESTADO == BLOQUEIO) || (ESTADO == AUTENTICACAO_ERRO))
            teclado_en = 1'b0;
        else
            teclado_en = 1'b1;

        display_en = !setup_on;

        // Prioridade do display: bloqueio > pisca da liberação > erros > contagem da porta
        bcd_pac = {6{COD_APAGA}};
        if (!rst) begin
            if (ESTADO == BLOQUEIO) begin
                bcd_pac = {6{COD_TRACO}};
            end else if (((ESTADO == LIBERACAO) || (ESTADO == LIBERACAO_PERFIL)) && (cont_pisca < 14'd15000)) begin
                if (fase_pisca < 10'd500)
                    bcd_pac = {6{COD_TRACO}};
                else
                    bcd_pac = {6{COD_APAGA}};
            end else if ((ESTADO <= NAO_PERTURBE_PERFIL) && (erros >= 3'd1) && (erros <= 3'd4)) begin
                bcd_pac.BCD0 = COD_TRACO;
                bcd_pac.BCD1 = (erros >= 3'd2) ? COD_TRACO : COD_APAGA;
                bcd_pac.BCD2 = (erros >= 3'd3) ? COD_TRACO : COD_APAGA;
                bcd_pac.BCD3 = (erros >= 3'd4) ? COD_TRACO : COD_APAGA;
                bcd_pac.BCD4 = COD_APAGA;
                bcd_pac.BCD5 = COD_APAGA;
            end else if (em_modo_porta_aberta) begin
                bcd_pac.BCD5 = COD_APAGA;
                bcd_pac.BCD4 = COD_APAGA;
                bcd_pac.BCD3 = COD_APAGA;
                bcd_pac.BCD2 = COD_APAGA;
                bcd_pac.BCD1 = dez_seg;
                bcd_pac.BCD0 = uni_seg;
            end
        end

        bip_continuo_ativo = !rst && em_modo_porta_aberta && (seg_restantes == 6'd0) && params_op.bip_status;

        case (tipo_bip)
            BIP_1_CURTO:  bip_padrao_ativo = (cont_bip < 10'd100);
            BIP_3_CURTOS: bip_padrao_ativo = (cont_bip < 10'd100) ||
                                             ((cont_bip >= 10'd200) && (cont_bip < 10'd300)) ||
                                             ((cont_bip >= 10'd400) && (cont_bip < 10'd500));
            BIP_1_LONGO:  bip_padrao_ativo = (cont_bip < 10'd1000);
            default:      bip_padrao_ativo = 1'b0;
        endcase

        if (rst || (ESTADO == SETUP_ATIVO))
            bip = 1'b0;
        else
            bip = bip_continuo_ativo || bip_padrao_ativo;
    end

    // Máquina de estados principal e controle de reset por tempo
    always @(posedge clk) begin
        if (rst) begin
            if (cont_rst < 14'd10000)
                cont_rst <= cont_rst + 14'd1;

            // Tranca, params_op e nao_perturbe preservam valor durante rst = 1
            ESTADO              <= REPOUSO;
            setup_on            <= 1'b0;
            tipo_bip            <= BIP_NENHUM;
            cont_bip            <= 10'd0;
            perfil_id           <= 4'd0;
            cont_janela_perfil  <= 13'd0;
            erros               <= 3'd0;
            nivel_bloqueio      <= 2'd0;
            cont_inop           <= 10'd0;
            cont_erros_60s      <= 16'd0;
            cont_bloqueio       <= 15'd0;
            cont_pisca          <= 14'd0;
            fase_pisca          <= 10'd0;
            cont_desbloqueio    <= 16'd0;
            cont_usos_visitante <= 4'd0;
            blq_valido          <= 1'b0;
            cont_btn_blq        <= 12'd0;
            btn_int_ant         <= btn_int_deb;
            btn_blq_ant         <= btn_blq_deb;
            btn_cfg_ant         <= btn_cfg_deb;
            digitos_ant         <= '1;
        end

        // Ao soltar o rst aplica o nível de reset conforme o tempo segurado
        else if (cont_rst > 14'd0) begin
            if (cont_rst < 14'd5000) begin
                // Reset rápido só reinicia estados e zera visitante
            end else if (cont_rst < 14'd10000) begin
                // Reset parcial apaga usuários e visitante, mantendo master, tempos e Não Perturbe
                params_op.senha_usuario     <= {8{SENHA_VAZIA}};
                params_op.senha_visitante   <= SENHA_VAZIA;
                params_op.visitante_usos    <= 4'd0;
                params_op.visitante_recarga <= 1'b0;
            end else begin
                // Reset total volta tudo para o padrão de fábrica
                params_op    <= SETUP_DEFAULT;
                nao_perturbe <= 1'b0;
            end

            // Define o estado inicial depois do reset conforme a porta e a tranca
            if (porta_fechada) begin
                tranca <= 1'b1;
                ESTADO <= ((cont_rst < 14'd10000) && nao_perturbe) ? NAO_PERTURBE : REPOUSO;
            end else if (!tranca) begin
                tranca        <= 1'b0;
                ESTADO        <= PORTA_ABERTA;
                seg_restantes <= (cont_rst >= 14'd10000) ? SETUP_DEFAULT.bip_time : params_op.bip_time;
                ms_sub        <= 10'd0;
            end else begin
                tranca <= 1'b1;
                ESTADO <= ((cont_rst < 14'd10000) && nao_perturbe) ? NAO_PERTURBE : REPOUSO;
            end

            cont_rst            <= 14'd0;
            setup_on            <= 1'b0;
            tipo_bip            <= BIP_NENHUM;
            cont_bip            <= 10'd0;
            cont_janela_perfil  <= 13'd0;
            erros               <= 3'd0;
            nivel_bloqueio      <= 2'd0;
            cont_inop           <= 10'd0;
            cont_erros_60s      <= 16'd0;
            cont_bloqueio       <= 15'd0;
            cont_pisca          <= 14'd0;
            fase_pisca          <= 10'd0;
            cont_desbloqueio    <= 16'd0;
            cont_usos_visitante <= 4'd0;
            blq_valido          <= 1'b0;
            cont_btn_blq        <= 12'd0;
            btn_int_ant         <= btn_int_deb;
            btn_blq_ant         <= btn_blq_deb;
            btn_cfg_ant         <= btn_cfg_deb;
            digitos_ant         <= digitos_value;
        end

        else begin
            btn_int_ant <= btn_int_deb;
            btn_blq_ant <= btn_blq_deb;
            btn_cfg_ant <= btn_cfg_deb;
            digitos_ant <= digitos_value;

            // Bip contínuo cancela qualquer padrão em andamento
            if (bip_continuo_ativo) begin
                tipo_bip <= BIP_NENHUM;
                cont_bip <= 10'd0;
            end else if (tipo_bip != BIP_NENHUM) begin
                if ((tipo_bip == BIP_1_CURTO  && cont_bip == 10'd99)  ||
                    (tipo_bip == BIP_3_CURTOS && cont_bip == 10'd499) ||
                    (tipo_bip == BIP_1_LONGO  && cont_bip == 10'd999)) begin
                    tipo_bip <= BIP_NENHUM;
                    cont_bip <= 10'd0;
                end else begin
                    cont_bip <= cont_bip + 10'd1;
                end
            end

            // Zera erros de 1 a 4 após 60s sem nova tentativa
            if ((ESTADO <= NAO_PERTURBE_PERFIL) && (erros >= 3'd1) && (erros <= 3'd4)) begin
                if (cont_erros_60s == 16'd59999) begin
                    erros          <= 3'd0;
                    cont_erros_60s <= 16'd0;
                end else begin
                    cont_erros_60s <= cont_erros_60s + 16'd1;
                end
            end

            if (em_modo_porta_aberta && !porta_fechada) begin
                if (seg_restantes > 6'd0) begin
                    if (ms_sub == 10'd999) begin
                        ms_sub        <= 10'd0;
                        seg_restantes <= seg_restantes - 6'd1;
                    end else begin
                        ms_sub <= ms_sub + 10'd1;
                    end
                end
            end

            // Na liberação, qualquer toque reinicia a janela de pisca de 15s e o tempo de 60s
            if ((ESTADO == LIBERACAO) || (ESTADO == LIBERACAO_PERFIL)) begin
                if (houve_toque) begin
                    cont_pisca       <= 14'd0;
                    fase_pisca       <= 10'd0;
                    cont_desbloqueio <= 16'd0;
                end else begin
                    if (cont_pisca < 14'd15000)
                        cont_pisca <= cont_pisca + 14'd1;
                    fase_pisca <= (fase_pisca == 10'd999) ? 10'd0 : (fase_pisca + 10'd1);
                    if (cont_desbloqueio < 16'd59999)
                        cont_desbloqueio <= cont_desbloqueio + 16'd1;
                end
            end

            case (ESTADO)
                REPOUSO: begin
                    if (ev_btn_interno) begin
                        tranca         <= 1'b0;
                        erros          <= 3'd0;
                        nivel_bloqueio <= 2'd0;
                        nao_perturbe   <= 1'b0;
                        cont_erros_60s <= 16'd0;
                        blq_valido     <= 1'b0;
                        cont_btn_blq   <= 12'd0;
                        tipo_bip       <= BIP_1_CURTO;
                        cont_bip       <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (ev_perfil) begin
                        blq_valido         <= 1'b0;
                        cont_btn_blq       <= 12'd0;
                        perfil_id          <= digitos_value.digits[0];
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= PERFIL;
                    end else begin
                        if (ev_timeout) begin
                            tipo_bip <= BIP_1_LONGO;
                            cont_bip <= 10'd0;
                        end

                        if (em_repouso_puro) begin
                            // Ativa Não Perturbe segurando botao_bloqueio por 3s desde o repouso puro
                            if (ev_btn_bloqueio_subida) begin
                                blq_valido   <= 1'b1;
                                cont_btn_blq <= 12'd1;
                            end else if (blq_valido && btn_blq_deb) begin
                                if (cont_btn_blq == 12'd2999) begin
                                    nao_perturbe <= 1'b1;
                                    blq_valido   <= 1'b0;
                                    cont_btn_blq <= 12'd0;
                                    ESTADO       <= NAO_PERTURBE;
                                end else begin
                                    cont_btn_blq <= cont_btn_blq + 12'd1;
                                end
                            end else begin
                                blq_valido   <= 1'b0;
                                cont_btn_blq <= 12'd0;
                            end
                        end else begin
                            blq_valido   <= 1'b0;
                            cont_btn_blq <= 12'd0;
                        end
                    end
                end

                PERFIL: begin
                    if (ev_btn_interno) begin
                        tranca             <= 1'b0;
                        erros              <= 3'd0;
                        nivel_bloqueio     <= 2'd0;
                        nao_perturbe       <= 1'b0;
                        cont_janela_perfil <= 13'd0;
                        cont_erros_60s     <= 16'd0;
                        tipo_bip           <= BIP_1_CURTO;
                        cont_bip           <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (ev_timeout) begin
                        cont_janela_perfil <= 13'd0;
                        tipo_bip           <= BIP_1_LONGO;
                        cont_bip           <= 10'd0;
                        ESTADO             <= REPOUSO;
                    end else if (ev_hash) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= REPOUSO;
                    end else if (ev_perfil) begin
                        perfil_id          <= digitos_value.digits[0];
                        cont_janela_perfil <= 13'd0;
                    end else if (ev_asterisco) begin
                        cont_janela_perfil <= 13'd0;
                        if ((perfil_id == 4'd9) && (cont_usos_visitante == 4'd0)) begin
                            // Visitante sem usos é ignorado sem bip nem erro
                            ESTADO <= REPOUSO;
                        end else if (senha_correta) begin
                            tranca         <= 1'b0;
                            erros          <= 3'd0;
                            nivel_bloqueio <= 2'd0;
                            nao_perturbe   <= 1'b0;
                            cont_erros_60s <= 16'd0;
                            tipo_bip       <= BIP_1_CURTO;
                            cont_bip       <= 10'd0;
                            if (perfil_id == 4'd9)
                                cont_usos_visitante <= cont_usos_visitante - 4'd1;
                            if (porta_fechada) begin
                                ESTADO     <= TRANCA_ABERTA;
                                seg_tranca <= params_op.tranca_aut_time;
                                ms_tranca  <= 10'd0;
                            end else begin
                                ESTADO        <= PORTA_ABERTA;
                                seg_restantes <= params_op.bip_time;
                                ms_sub        <= 10'd0;
                            end
                        end else begin
                            tipo_bip <= BIP_3_CURTOS;
                            cont_bip <= 10'd0;
                            if (erros == 3'd4) begin
                                erros          <= 3'd5;
                                nivel_bloqueio <= 2'd1;
                                cont_bloqueio  <= 15'd0;
                                cont_erros_60s <= 16'd0;
                                ESTADO         <= BLOQUEIO;
                            end else begin
                                erros          <= erros + 3'd1;
                                cont_inop      <= 10'd0;
                                cont_erros_60s <= 16'd0;
                                ESTADO         <= SENHA_ERRADA;
                            end
                        end
                    end else if (cont_janela_perfil == 13'd4999) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= REPOUSO;
                    end else begin
                        cont_janela_perfil <= cont_janela_perfil + 13'd1;
                    end
                end

                SENHA_ERRADA: begin
                    if (ev_btn_interno) begin
                        tranca         <= 1'b0;
                        erros          <= 3'd0;
                        nivel_bloqueio <= 2'd0;
                        nao_perturbe   <= 1'b0;
                        cont_inop      <= 10'd0;
                        cont_erros_60s <= 16'd0;
                        tipo_bip       <= BIP_1_CURTO;
                        cont_bip       <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (cont_inop == 10'd999) begin
                        cont_inop <= 10'd0;
                        ESTADO    <= nao_perturbe ? NAO_PERTURBE : REPOUSO;
                    end else begin
                        cont_inop <= cont_inop + 10'd1;
                    end
                end

                NAO_PERTURBE: begin
                    if (ev_btn_interno) begin
                        tranca         <= 1'b0;
                        erros          <= 3'd0;
                        nivel_bloqueio <= 2'd0;
                        nao_perturbe   <= 1'b0;
                        cont_erros_60s <= 16'd0;
                        tipo_bip       <= BIP_1_CURTO;
                        cont_bip       <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (ev_timeout) begin
                        tipo_bip <= BIP_1_LONGO;
                        cont_bip <= 10'd0;
                    end else if (ev_perfil && (digitos_value.digits[0] == 4'd0)) begin
                        // No Não Perturbe só aceita perfil master A+0
                        perfil_id          <= 4'd0;
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= NAO_PERTURBE_PERFIL;
                    end
                end

                NAO_PERTURBE_PERFIL: begin
                    if (ev_btn_interno) begin
                        tranca             <= 1'b0;
                        erros              <= 3'd0;
                        nivel_bloqueio     <= 2'd0;
                        nao_perturbe       <= 1'b0;
                        cont_janela_perfil <= 13'd0;
                        cont_erros_60s     <= 16'd0;
                        tipo_bip           <= BIP_1_CURTO;
                        cont_bip           <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (ev_timeout) begin
                        cont_janela_perfil <= 13'd0;
                        tipo_bip           <= BIP_1_LONGO;
                        cont_bip           <= 10'd0;
                        ESTADO             <= NAO_PERTURBE;
                    end else if (ev_hash) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= NAO_PERTURBE;
                    end else if (ev_perfil && (digitos_value.digits[0] == 4'd0)) begin
                        perfil_id          <= 4'd0;
                        cont_janela_perfil <= 13'd0;
                    end else if (ev_asterisco) begin
                        cont_janela_perfil <= 13'd0;
                        if (senha_correta) begin
                            tranca         <= 1'b0;
                            erros          <= 3'd0;
                            nivel_bloqueio <= 2'd0;
                            nao_perturbe   <= 1'b0;
                            cont_erros_60s <= 16'd0;
                            tipo_bip       <= BIP_1_CURTO;
                            cont_bip       <= 10'd0;
                            if (porta_fechada) begin
                                ESTADO     <= TRANCA_ABERTA;
                                seg_tranca <= params_op.tranca_aut_time;
                                ms_tranca  <= 10'd0;
                            end else begin
                                ESTADO        <= PORTA_ABERTA;
                                seg_restantes <= params_op.bip_time;
                                ms_sub        <= 10'd0;
                            end
                        end else begin
                            tipo_bip <= BIP_3_CURTOS;
                            cont_bip <= 10'd0;
                            if (erros == 3'd4) begin
                                erros          <= 3'd5;
                                nivel_bloqueio <= 2'd1;
                                cont_bloqueio  <= 15'd0;
                                cont_erros_60s <= 16'd0;
                                ESTADO         <= BLOQUEIO;
                            end else begin
                                erros          <= erros + 3'd1;
                                cont_inop      <= 10'd0;
                                cont_erros_60s <= 16'd0;
                                ESTADO         <= SENHA_ERRADA;
                            end
                        end
                    end else if (cont_janela_perfil == 13'd4999) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= NAO_PERTURBE;
                    end else begin
                        cont_janela_perfil <= cont_janela_perfil + 13'd1;
                    end
                end

                BLOQUEIO: begin
                    if (ev_btn_interno) begin
                        tranca         <= 1'b0;
                        erros          <= 3'd0;
                        nivel_bloqueio <= 2'd0;
                        nao_perturbe   <= 1'b0;
                        cont_bloqueio  <= 15'd0;
                        tipo_bip       <= BIP_1_CURTO;
                        cont_bip       <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (cont_bloqueio == (limite_bloqueio - 15'd1)) begin
                        cont_bloqueio      <= 15'd0;
                        cont_pisca         <= 14'd0;
                        fase_pisca         <= 10'd0;
                        cont_desbloqueio   <= 16'd0;
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= LIBERACAO;
                    end else begin
                        cont_bloqueio <= cont_bloqueio + 15'd1;
                    end
                end

                LIBERACAO: begin
                    if (ev_btn_interno) begin
                        tranca             <= 1'b0;
                        erros              <= 3'd0;
                        nivel_bloqueio     <= 2'd0;
                        nao_perturbe       <= 1'b0;
                        cont_janela_perfil <= 13'd0;
                        tipo_bip           <= BIP_1_CURTO;
                        cont_bip           <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (!houve_toque && (cont_desbloqueio == 16'd59999)) begin
                        // 60s sem toque na liberação zera erros e nível, mas mantém Não Perturbe
                        erros          <= 3'd0;
                        nivel_bloqueio <= 2'd0;
                        ESTADO         <= nao_perturbe ? NAO_PERTURBE : REPOUSO;
                    end else if (ev_timeout) begin
                        tipo_bip <= BIP_1_LONGO;
                        cont_bip <= 10'd0;
                    end else if (ev_perfil) begin
                        if (!nao_perturbe || (digitos_value.digits[0] == 4'd0)) begin
                            perfil_id          <= digitos_value.digits[0];
                            cont_janela_perfil <= 13'd0;
                            ESTADO             <= LIBERACAO_PERFIL;
                        end
                    end
                end

                LIBERACAO_PERFIL: begin
                    if (ev_btn_interno) begin
                        tranca             <= 1'b0;
                        erros              <= 3'd0;
                        nivel_bloqueio     <= 2'd0;
                        nao_perturbe       <= 1'b0;
                        cont_janela_perfil <= 13'd0;
                        tipo_bip           <= BIP_1_CURTO;
                        cont_bip           <= 10'd0;
                        if (porta_fechada) begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= params_op.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end else begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= params_op.bip_time;
                            ms_sub        <= 10'd0;
                        end
                    end else if (ev_timeout) begin
                        cont_janela_perfil <= 13'd0;
                        tipo_bip           <= BIP_1_LONGO;
                        cont_bip           <= 10'd0;
                        ESTADO             <= LIBERACAO;
                    end else if (ev_hash) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= LIBERACAO;
                    end else if (ev_perfil && (!nao_perturbe || (digitos_value.digits[0] == 4'd0))) begin
                        perfil_id          <= digitos_value.digits[0];
                        cont_janela_perfil <= 13'd0;
                    end else if (ev_asterisco) begin
                        cont_janela_perfil <= 13'd0;
                        if ((perfil_id == 4'd9) && (cont_usos_visitante == 4'd0)) begin
                            // Visitante sem usos conta só como toque e não gasta a tentativa da liberação
                            ESTADO <= LIBERACAO;
                        end else if (senha_correta) begin
                            tranca         <= 1'b0;
                            erros          <= 3'd0;
                            nivel_bloqueio <= 2'd0;
                            nao_perturbe   <= 1'b0;
                            tipo_bip       <= BIP_1_CURTO;
                            cont_bip       <= 10'd0;
                            if (perfil_id == 4'd9)
                                cont_usos_visitante <= cont_usos_visitante - 4'd1;
                            if (porta_fechada) begin
                                ESTADO     <= TRANCA_ABERTA;
                                seg_tranca <= params_op.tranca_aut_time;
                                ms_tranca  <= 10'd0;
                            end else begin
                                ESTADO        <= PORTA_ABERTA;
                                seg_restantes <= params_op.bip_time;
                                ms_sub        <= 10'd0;
                            end
                        end else begin
                            tipo_bip      <= BIP_3_CURTOS;
                            cont_bip      <= 10'd0;
                            cont_bloqueio <= 15'd0;
                            if (nivel_bloqueio < 2'd3)
                                nivel_bloqueio <= nivel_bloqueio + 2'd1;
                            ESTADO        <= BLOQUEIO;
                        end
                    end else if (cont_janela_perfil == 13'd4999) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= LIBERACAO;
                    end else begin
                        cont_janela_perfil <= cont_janela_perfil + 13'd1;
                    end
                end

                TRANCA_ABERTA: begin
                    if (!porta_fechada) begin
                        ESTADO        <= PORTA_ABERTA;
                        seg_restantes <= params_op.bip_time;
                        ms_sub        <= 10'd0;
                    end else if (ev_btn_interno) begin
                        tranca <= 1'b1;
                        ESTADO <= nao_perturbe ? NAO_PERTURBE : REPOUSO;
                    end else begin
                        if (ms_tranca == 10'd999) begin
                            ms_tranca <= 10'd0;
                            if (seg_tranca <= 6'd1) begin
                                tranca <= 1'b1;
                                ESTADO <= nao_perturbe ? NAO_PERTURBE : REPOUSO;
                            end else begin
                                seg_tranca <= seg_tranca - 6'd1;
                            end
                        end else begin
                            ms_tranca <= ms_tranca + 10'd1;
                        end
                    end
                end

                PORTA_ABERTA: begin
                    if (porta_fechada) begin
                        ESTADO     <= TRANCA_ABERTA;
                        seg_tranca <= params_op.tranca_aut_time;
                        ms_tranca  <= 10'd0;
                    end else if (ev_btn_config && !nao_perturbe) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= AUTENTICACAO;
                    end
                end

                AUTENTICACAO: begin
                    if (porta_fechada) begin
                        ESTADO     <= TRANCA_ABERTA;
                        seg_tranca <= params_op.tranca_aut_time;
                        ms_tranca  <= 10'd0;
                    end else if (ev_hash) begin
                        ESTADO <= PORTA_ABERTA;
                    end else if (ev_perfil && (digitos_value.digits[0] == 4'd0)) begin
                        perfil_id          <= 4'd0;
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= AUTENTICACAO_PERFIL;
                    end
                end

                AUTENTICACAO_PERFIL: begin
                    if (porta_fechada) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= TRANCA_ABERTA;
                        seg_tranca         <= params_op.tranca_aut_time;
                        ms_tranca          <= 10'd0;
                    end else if (ev_hash) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= PORTA_ABERTA;
                    end else if (ev_perfil && (digitos_value.digits[0] == 4'd0)) begin
                        perfil_id          <= 4'd0;
                        cont_janela_perfil <= 13'd0;
                    end else if (ev_asterisco) begin
                        cont_janela_perfil <= 13'd0;
                        if (senha_correta) begin
                            setup_on <= 1'b1;
                            tipo_bip <= BIP_NENHUM;
                            cont_bip <= 10'd0;
                            ESTADO   <= SETUP_ATIVO;
                        end else begin
                            if (!bip_continuo_ativo) begin
                                tipo_bip <= BIP_3_CURTOS;
                                cont_bip <= 10'd0;
                            end
                            cont_inop <= 10'd0;
                            ESTADO    <= AUTENTICACAO_ERRO;
                        end
                    end else if (cont_janela_perfil == 13'd4999) begin
                        cont_janela_perfil <= 13'd0;
                        ESTADO             <= AUTENTICACAO;
                    end else begin
                        cont_janela_perfil <= cont_janela_perfil + 13'd1;
                    end
                end

                AUTENTICACAO_ERRO: begin
                    if (porta_fechada) begin
                        cont_inop  <= 10'd0;
                        ESTADO     <= TRANCA_ABERTA;
                        seg_tranca <= params_op.tranca_aut_time;
                        ms_tranca  <= 10'd0;
                    end else if (cont_inop == 10'd999) begin
                        cont_inop <= 10'd0;
                        ESTADO    <= AUTENTICACAO;
                    end else begin
                        cont_inop <= cont_inop + 10'd1;
                    end
                end

                SETUP_ATIVO: begin
                    if (data_setup_ok) begin
                        params_op <= data_setup_new;
                        setup_on  <= 1'b0;
                        if (data_setup_new.visitante_recarga)
                            cont_usos_visitante <= data_setup_new.visitante_usos;

                        if (!porta_fechada) begin
                            ESTADO        <= PORTA_ABERTA;
                            seg_restantes <= data_setup_new.bip_time;
                            ms_sub        <= 10'd0;
                        end else begin
                            ESTADO     <= TRANCA_ABERTA;
                            seg_tranca <= data_setup_new.tranca_aut_time;
                            ms_tranca  <= 10'd0;
                        end
                    end
                end

                default: ESTADO <= REPOUSO;
            endcase
        end
    end

endmodule