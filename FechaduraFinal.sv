package fechadura_pkg;
  // Barramento do teclado: digits[0] = último dígito digitado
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
 
  localparam logic [3:0] COD_TRACO = 4'hA;   // "-"
  localparam logic [3:0] COD_E     = 4'hE;   // "E"
  localparam logic [3:0] COD_APAGA = 4'hF;   // display apagado
  localparam senhaPac_t  SENHA_VAZIA = '1;    // 12 x F
 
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

import fechadura_pkg::*;

module fechadura (
  input 	logic 		clk, 
  input 	logic  		rst,
  input		logic  		sensor_contato,
  input		logic  		botao_interno,
  input 	logic  		botao_bloqueio,
  input 	logic  		botao_config,
  input 	logic [3:0] col_matriz,
  output 	logic [3:0] lin_matriz,
  output 	logic [6:0] dispHEX0, 
  output 	logic [6:0] dispHEX1,
  output 	logic [6:0] dispHEX2, 
  output 	logic [6:0] dispHEX3, 
  output 	logic [6:0] dispHEX4, 
  output 	logic [6:0] dispHEX5,
  output 	logic 		tranca,
  output 	logic 		bip
);

  // Divisor de frequencia 50 MHz -> 1 kHz
  logic [14:0] cont_div = 15'd0;
  logic        clk_1khz = 1'b0;

  always @(posedge clk) begin
    if (cont_div < 15'd24999) begin
      cont_div <= cont_div + 15'd1;
    end else begin
      cont_div <= 15'd0;
      clk_1khz <= ~clk_1khz;
    end
  end

  // Sincronizador e debounce de 100 ciclos
  logic       rst_ff1  = 1'b0, rst_sync  = 1'b0, rst_deb            = 1'b0;
  logic       sens_ff1 = 1'b1, sens_sync = 1'b1, sensor_contato_deb = 1'b1;
  logic       bint_ff1 = 1'b0, bint_sync = 1'b0, botao_interno_deb  = 1'b0;
  logic       bblq_ff1 = 1'b0, bblq_sync = 1'b0, botao_bloqueio_deb = 1'b0;
  logic       bcfg_ff1 = 1'b0, bcfg_sync = 1'b0, botao_config_deb   = 1'b0;

  logic [6:0] cont_deb_rst  = 7'd0;
  logic [6:0] cont_deb_sens = 7'd0;
  logic [6:0] cont_deb_bint = 7'd0;
  logic [6:0] cont_deb_bblq = 7'd0;
  logic [6:0] cont_deb_bcfg = 7'd0;

  always @(posedge clk_1khz) begin
    rst_ff1  <= rst;            rst_sync  <= rst_ff1;
    sens_ff1 <= sensor_contato; sens_sync <= sens_ff1;
    bint_ff1 <= botao_interno;  bint_sync <= bint_ff1;
    bblq_ff1 <= botao_bloqueio; bblq_sync <= bblq_ff1;
    bcfg_ff1 <= botao_config;   bcfg_sync <= bcfg_ff1;

    if (rst_sync != rst_deb) begin
      if (cont_deb_rst == 7'd99) begin
        rst_deb      <= rst_sync;
        cont_deb_rst <= 7'd0;
      end else begin
        cont_deb_rst <= cont_deb_rst + 7'd1;
      end
    end else begin
      cont_deb_rst <= 7'd0;
    end

    if (sens_sync != sensor_contato_deb) begin
      if (cont_deb_sens == 7'd99) begin
        sensor_contato_deb <= sens_sync;
        cont_deb_sens      <= 7'd0;
      end else begin
        cont_deb_sens <= cont_deb_sens + 7'd1;
      end
    end else begin
      cont_deb_sens <= 7'd0;
    end

    if (bint_sync != botao_interno_deb) begin
      if (cont_deb_bint == 7'd99) begin
        botao_interno_deb <= bint_sync;
        cont_deb_bint     <= 7'd0;
      end else begin
        cont_deb_bint <= cont_deb_bint + 7'd1;
      end
    end else begin
      cont_deb_bint <= 7'd0;
    end

    if (bblq_sync != botao_bloqueio_deb) begin
      if (cont_deb_bblq == 7'd99) begin
        botao_bloqueio_deb <= bblq_sync;
        cont_deb_bblq      <= 7'd0;
      end else begin
        cont_deb_bblq <= cont_deb_bblq + 7'd1;
      end
    end else begin
      cont_deb_bblq <= 7'd0;
    end

    if (bcfg_sync != botao_config_deb) begin
      if (cont_deb_bcfg == 7'd99) begin
        botao_config_deb <= bcfg_sync;
        cont_deb_bcfg    <= 7'd0;
      end else begin
        cont_deb_bcfg <= cont_deb_bcfg + 7'd1;
      end
    end else begin
      cont_deb_bcfg <= 7'd0;
    end
  end

  // Sinais internos
  digitosPac_t digitos_value;
  logic        digitos_valid;
  logic        teclado_en;
  logic        setup_on;
  setupPac_t   data_setup_new;
  logic        data_setup_ok;
  bcdPac_t     bcd_op;
  logic        display_en_op;
  bcdPac_t     bcd_setup;
  logic        display_en_setup;

  // Instancias dos submodulos
  decodificador_de_teclado u_teclado (
    .clk           (clk_1khz),
    .enable        (teclado_en),
    .rst           (rst_deb),
    .col_matriz    (col_matriz),
    .lin_matriz    (lin_matriz),
    .digitos_value (digitos_value),
    .digitos_valid (digitos_valid)
  );

  operacional u_operacional (
    .clk            (clk_1khz),
    .rst            (rst_deb),
    .sensor_contato (sensor_contato_deb),
    .botao_interno  (botao_interno_deb),
    .botao_bloqueio (botao_bloqueio_deb),
    .botao_config   (botao_config_deb),
    .data_setup_new (data_setup_new),
    .data_setup_ok  (data_setup_ok),
    .digitos_value  (digitos_value),
    .digitos_valid  (digitos_valid),
    .bcd_pac        (bcd_op),
    .teclado_en     (teclado_en),
    .display_en     (display_en_op),
    .setup_on       (setup_on),
    .tranca         (tranca),
    .bip            (bip)
  );

  setup u_setup (
    .clk            (clk_1khz),
    .rst            (rst_deb),
    .setup_on       (setup_on),
    .digitos_value  (digitos_value),
    .digitos_valid  (digitos_valid),
    .display_en     (display_en_setup),
    .bcd_pac        (bcd_setup),
    .data_setup_new (data_setup_new),
    .data_setup_ok  (data_setup_ok)
  );

  display u_display (
    .bcd_op    (bcd_op),
    .en_op     (display_en_op),
    .bcd_setup (bcd_setup),
    .en_setup  (display_en_setup),
    .HEX0      (dispHEX0),
    .HEX1      (dispHEX1),
    .HEX2      (dispHEX2),
    .HEX3      (dispHEX3),
    .HEX4      (dispHEX4),
    .HEX5      (dispHEX5)
  );

endmodule

module decodificador_de_teclado (
    input  logic        clk,          // 1 kHz
    input  logic        enable,
    input  logic        rst,          // assíncrono, ativo em 1
    input  logic [3:0]  col_matriz,   // 0 = tecla pressionada
    output logic [3:0]  lin_matriz,   // ativa em 0, uma linha por ciclo
    output digitosPac_t digitos_value,
    output logic        digitos_valid
); 

    logic [31:0] cont_debounce   = 0; 
    logic [31:0] time_out        = 0; 
    logic [31:0] temp_A          = 0;
    logic [31:0] cont_debounce_A = 0; 
    logic [31:0] temp            = 0; 
    logic [31:0] cont_press      = 0; 

    logic tem_num   = 1'b0; 
    logic A_solto   = 1'b0;
    logic buffer    = 1'b0;
    logic num_solto = 1'b1;

    logic tecla_valida;
  
    typedef enum logic [4:0] {
        IDLE, VARREDURA, DEBOUNCE, OPERADOR, FUNCAO_NUM, AGUARDA, PRESSIONANDO, FUNCAO_A,
        VARREDURA_A, DEBOUNCE_A, FUNCAO_A_NUM, AGUARDA_SOLTURA_A_NUM, ENVIA_A_NUM, FUNCAO_SO_A,
        FUNCAO_ESPECIAL, AGUARDA_ESPECIAL, VARREDURA_ESPECIAL, PROCESSO_DE_CONFIRMACAO, LIMPEZA, AGUARDANDO, TIMEOUT, DEFAULT
    } estado_teclado_t;

    estado_teclado_t ESTADO = VARREDURA;
  
    logic [3:0] col_ff1 = 4'b1111, col_sync = 4'b1111, lin_d1 = 4'b1111, lin_d2 = 4'b1111;
    logic [3:0] tecla_atual;

    // Próxima linha da varredura de lin_matriz
    logic [3:0] prox_lin; 

    logic [3:0] tecla_salva = 4'h0;
    logic [3:0] linha_salva = 4'b1111;
    logic [3:0] col_salva   = 4'b1111;

    // Controle da combinação A + número e letras especiais
    logic [3:0]  num_salvo        = 4'h0;  
    logic [3:0]  linha_num_A      = 4'b1111;
    logic [3:0]  col_num_A        = 4'b0000; 
    logic [31:0] cont_soltura_A   = 0; 
    logic [31:0] cont_soltura_num = 0;
    logic        num_invalido_esp = 1'b0;

    logic pino_A_solto;
    assign pino_A_solto = (lin_d2 == 4'b0111) && (col_sync[0] == 1'b1);

    logic pino_num_A_solto;
    assign pino_num_A_solto = (lin_d2 == linha_num_A) && ((col_sync & col_num_A) != 4'b0000);

    logic [31:0] cont_soltura = 0;
    logic        tecla_salva_solta;
    assign tecla_salva_solta = (lin_d2 == linha_salva) && ((col_sync & ~col_salva) != 4'b0000);
    logic [2:0]  ciclos_livre = 3'd4;

    initial begin
        lin_matriz    = 4'b1111;
        digitos_value = '1;
        digitos_valid = 1'b0;
    end

    always_comb begin
        case (lin_matriz)
            4'b0111: prox_lin = 4'b1011;
            4'b1011: prox_lin = 4'b1101;
            4'b1101: prox_lin = 4'b1110;
            default: prox_lin = 4'b0111;
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst)
            lin_matriz <= 4'b1111;
        else
            lin_matriz <= prox_lin;
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            col_ff1  <= 4'b1111;
            col_sync <= 4'b1111;
            lin_d1   <= 4'b1111;
            lin_d2   <= 4'b1111;
        end else begin
            col_ff1  <= col_matriz;
            col_sync <= col_ff1;
            lin_d1   <= lin_matriz;
            lin_d2   <= lin_d1;
        end
    end

always_comb begin
    tecla_atual  = 4'h0;
    tecla_valida = 1'b0;
 
        casez ({lin_d2, col_sync})
            8'b0111_0???: begin tecla_atual = 4'h1; tecla_valida = 1'b1; end // Tecla 1 (col[3]=0)
            8'b0111_10??: begin tecla_atual = 4'h2; tecla_valida = 1'b1; end // Tecla 2 (col[2]=0)
            8'b0111_110?: begin tecla_atual = 4'h3; tecla_valida = 1'b1; end // Tecla 3 (col[1]=0)
            8'b0111_1110: begin tecla_atual = 4'hA; tecla_valida = 1'b1; end // Tecla A (col[0]=0)
            8'b1011_0???: begin tecla_atual = 4'h4; tecla_valida = 1'b1; end // Tecla 4
            8'b1011_10??: begin tecla_atual = 4'h5; tecla_valida = 1'b1; end // Tecla 5
            8'b1011_110?: begin tecla_atual = 4'h6; tecla_valida = 1'b1; end // Tecla 6
            8'b1011_1110: begin tecla_atual = 4'hB; tecla_valida = 1'b1; end // Tecla B
            8'b1101_0???: begin tecla_atual = 4'h7; tecla_valida = 1'b1; end // Tecla 7
            8'b1101_10??: begin tecla_atual = 4'h8; tecla_valida = 1'b1; end // Tecla 8
            8'b1101_110?: begin tecla_atual = 4'h9; tecla_valida = 1'b1; end // Tecla 9
            8'b1101_1110: begin tecla_atual = 4'hC; tecla_valida = 1'b1; end // Tecla C
            // Linha 4 (1110): *, 0, #, D
            8'b1110_0???: begin tecla_atual = 4'hE; tecla_valida = 1'b1; end // Tecla *
            8'b1110_10??: begin tecla_atual = 4'h0; tecla_valida = 1'b1; end // Tecla 0
            8'b1110_110?: begin tecla_atual = 4'hF; tecla_valida = 1'b1; end // Tecla #
            8'b1110_1110: begin tecla_atual = 4'hD; tecla_valida = 1'b1; end // Tecla D
            default:      begin tecla_atual = 4'h0; tecla_valida = 1'b0; end // nenhuma tecla
        endcase
end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ESTADO           <= VARREDURA;
            temp             <= 0;
            temp_A           <= 0;
            time_out         <= 0;
            cont_debounce    <= 0;
            cont_debounce_A  <= 0;
            cont_press       <= 0;
            cont_soltura     <= 0;
            cont_soltura_A   <= 0;
            cont_soltura_num <= 0;
            ciclos_livre     <= 3'd4; 
            buffer           <= 1'b0;
            tem_num          <= 1'b0;
            A_solto          <= 1'b0;
            num_solto        <= 1'b1;
            num_invalido_esp <= 1'b0;
            tecla_salva      <= 4'h0;
            linha_salva      <= 4'b1111;
            col_salva        <= 4'b1111;
            num_salvo        <= 4'h0;
            linha_num_A      <= 4'b1111;
            col_num_A        <= 4'b0000;
            digitos_value    <= '1;
            digitos_valid    <= 1'b0;
        end
        else if (!enable) begin
            ESTADO           <= VARREDURA;
            temp             <= 0;
            temp_A           <= 0;
            time_out         <= 0;
            cont_debounce    <= 0;
            cont_debounce_A  <= 0;
            cont_press       <= 0;
            cont_soltura     <= 0;
            cont_soltura_A   <= 0;
            cont_soltura_num <= 0;
            ciclos_livre     <= 3'd4; 
            buffer           <= 1'b0;
            tem_num          <= 1'b0;
            A_solto          <= 1'b0;
            num_solto        <= 1'b1;
            num_invalido_esp <= 1'b0;
            tecla_salva      <= 4'h0;
            linha_salva      <= 4'b1111;
            col_salva        <= 4'b1111;
            num_salvo        <= 4'h0;
            linha_num_A      <= 4'b1111;
            col_num_A        <= 4'b0000;
            digitos_value    <= '1;
            digitos_valid    <= 1'b0;
        end
        else begin
        if (tecla_valida)
            ciclos_livre <= 3'd0;
        else if (ciclos_livre < 3'd4)
            ciclos_livre <= ciclos_livre + 3'd1;
        case(ESTADO)
            IDLE: begin
                ESTADO <= VARREDURA;
            end
          
            VARREDURA: begin
                if (tecla_valida && ciclos_livre >= 3'd4) begin
                    tecla_salva   <= tecla_atual; // Memoriza qual tecla foi apertada
                    linha_salva   <= lin_d2;      // Memoriza a linha da tecla
                    col_salva <=(col_sync[3] == 1'b0) ? 4'b0111 :
                                (col_sync[2] == 1'b0) ? 4'b1011 :
                                (col_sync[1] == 1'b0) ? 4'b1101 : 4'b1110;    // Memoriza a coluna da tecla
                    cont_debounce <= 1;
                    if (buffer == 1'b1)
                        time_out <= time_out + 1;
                    ESTADO        <= DEBOUNCE;
                end 
                else begin
                    if (buffer == 1'b1) begin
                        if (time_out >= 4999) begin
                            ESTADO   <= TIMEOUT;
                        end else begin
                            time_out <= time_out + 1;
                            ESTADO   <= VARREDURA;
                        end
                    end 
                    else begin
                        time_out <= 0;
                        ESTADO   <= VARREDURA;
                    end
                end
            end

            DEBOUNCE: begin
                if (buffer == 1'b1)
                    time_out <= time_out + 1;
                if (lin_d2 == linha_salva && (col_sync & ~col_salva) != 4'b0000) begin
                    cont_debounce <= 0;
                    ESTADO <= VARREDURA;
                end else if (cont_debounce < 99) begin
                    cont_debounce <= cont_debounce + 1;
                    ESTADO <= DEBOUNCE;
                end else begin
                    cont_debounce <= 0;
                    ESTADO <= OPERADOR;
                end
            end 

            OPERADOR: begin
                time_out <= 0;
                if (tecla_salva >= 4'h0 && tecla_salva <= 4'h9) 
                    ESTADO <= FUNCAO_NUM;
                else if (tecla_salva == 4'hA)
                    ESTADO <= FUNCAO_A;
                else if (tecla_salva == 4'hE) // Apenas o '*'
                    ESTADO <= PROCESSO_DE_CONFIRMACAO;
                else // Teclas especiais: B, C, D e #
                    ESTADO <= FUNCAO_ESPECIAL;
            end

            FUNCAO_NUM: begin
                digitos_value.digits <= {digitos_value.digits[18:0], tecla_salva};
                buffer <= 1'b1;
                cont_press <= 0;
                cont_soltura <= 0;
                ESTADO <= AGUARDA;
            end

            AGUARDA: begin
                if (cont_soltura == 0) begin
                    if (tecla_salva_solta) cont_soltura <= 1;
                end else begin
                    if (lin_d2 == linha_salva && !tecla_salva_solta)
                        cont_soltura <= 0;
                    else
                        cont_soltura <= cont_soltura + 1;
                end

                if (cont_soltura >= 99) begin
                    cont_soltura <= 0;
                    cont_press   <= 0;
                    time_out     <= 100;
                    ESTADO       <= VARREDURA;
                end else if (cont_press >= 1999) begin
                    digitos_value.digits <= {digitos_value.digits[18:0], tecla_salva};
                    cont_press           <= 0;
                    ESTADO               <= PRESSIONANDO;
                end else begin
                    cont_press <= cont_press + 1;
                    ESTADO     <= AGUARDA;
                end
            end

            PRESSIONANDO: begin
                if (cont_soltura == 0) begin
                    if (tecla_salva_solta) cont_soltura <= 1;
                end else begin
                    if (lin_d2 == linha_salva && !tecla_salva_solta)
                        cont_soltura <= 0;
                    else
                        cont_soltura <= cont_soltura + 1;
                end

                if (cont_soltura >= 99) begin
                    cont_soltura <= 0;
                    cont_press   <= 0;
                    time_out     <= 100;
                    ESTADO       <= VARREDURA;
                end else if (cont_press >= 999) begin
                    digitos_value.digits <= {digitos_value.digits[18:0], tecla_salva};
                    cont_press           <= 0;
                    ESTADO               <= PRESSIONANDO;
                end else begin
                    cont_press <= cont_press + 1;
                    ESTADO     <= PRESSIONANDO;
                end
            end

            FUNCAO_A: begin
                temp_A <= 101;
                tem_num <= 1'b0;
                A_solto <= 1'b0;
                num_solto <= 1'b1;
                cont_soltura_A <= 0;
                cont_soltura_num <= 0;
                ESTADO <= VARREDURA_A;
            end

            VARREDURA_A: begin
                if (!A_solto) begin
                    if (cont_soltura_A == 0) begin
                        temp_A <= temp_A + 1;
                        if (pino_A_solto) cont_soltura_A <= 1;
                    end else begin
                        if (lin_d2 == 4'b0111 && !pino_A_solto) begin
                            cont_soltura_A <= 0;
                            temp_A         <= temp_A + cont_soltura_A + 1;
                        end else if (cont_soltura_A >= 99) begin
                            A_solto        <= 1'b1; // soltura de A confirmada
                        end else begin
                            cont_soltura_A <= cont_soltura_A + 1;
                        end
                    end
                end
 
                if (A_solto) begin
                    if (tem_num) begin
                        ESTADO <= ENVIA_A_NUM;
                    end else if (temp_A >= 5000) begin
                        ESTADO <= FUNCAO_SO_A; // Sa A por >= 5000 ciclos
                    end else begin
                        time_out     <= 100;
                        cont_soltura <= 0;
                        ESTADO       <= VARREDURA;
                    end
                end else if (tecla_valida && tecla_atual <= 4'h9 && cont_soltura_A == 0) begin
                    tecla_salva <= tecla_atual;
                    linha_num_A     <= lin_d2;
                    col_num_A <= (tecla_atual == 4'h1 || tecla_atual == 4'h4 || tecla_atual == 4'h7) ? 4'b1000 :
                        (tecla_atual == 4'h2 || tecla_atual == 4'h5 || tecla_atual == 4'h8 || tecla_atual == 4'h0) ? 4'b0100 : 4'b0010; // colunas de 3, 6, 9
                    cont_debounce_A <= 1;
                    ESTADO          <= DEBOUNCE_A;
                end else begin
                    ESTADO <= VARREDURA_A;
                end
            end

            DEBOUNCE_A: begin
                if (!A_solto) begin
                    if (cont_soltura_A == 0) begin
                        temp_A <= temp_A + 1;
                        if (pino_A_solto) cont_soltura_A <= 1;
                    end else begin
                        if (lin_d2 == 4'b0111 && !pino_A_solto) begin
                            cont_soltura_A <= 0;
                            temp_A         <= temp_A + cont_soltura_A + 1;
                        end else if (cont_soltura_A >= 99) begin
                            A_solto <= 1'b1;
                        end else begin
                            cont_soltura_A <= cont_soltura_A + 1;
                        end
                    end
                end
 
                if (pino_num_A_solto) begin
                    cont_debounce_A <= 0;
                    ESTADO          <= VARREDURA_A;
                end else if (cont_debounce_A < 99) begin  //continua no debounce_A
                    cont_debounce_A <= cont_debounce_A + 1;
                    ESTADO          <= DEBOUNCE_A;
                end else begin  //vai para funcao A num
                    cont_debounce_A <= 0;
                    ESTADO          <= FUNCAO_A_NUM;
                end
            end

            FUNCAO_A_NUM: begin
                num_salvo <= tecla_salva;
                tem_num <= 1'b1;
                num_solto <= 1'b0;
                cont_soltura_num <= 0;
                ESTADO <= AGUARDA_SOLTURA_A_NUM;
            end

            AGUARDA_SOLTURA_A_NUM: begin
                if(!A_solto) begin
                    if(cont_soltura_A == 0) begin
                        if(pino_A_solto) cont_soltura_A <= 1;
                    end else begin
                        if(lin_d2 ==4'b0111 && !pino_A_solto)
                            cont_soltura_A <= 0;
                        else if(cont_soltura_A >= 99)
                        A_solto <= 1'b1;
                        else
                        cont_soltura_A <= cont_soltura_A +1;
                    end
                end
                if(!num_solto) begin
                    if(cont_soltura_num == 0) begin
                        if(pino_num_A_solto) cont_soltura_num <= 1;
                    end else begin
                        if(lin_d2 == linha_num_A && !pino_num_A_solto)
                        cont_soltura_num <= 0;
                    else if(cont_soltura_num >= 99)
                        num_solto <= 1'b1;
                    else
                        cont_soltura_num <= cont_soltura_num + 1;
                    end
                end
                if(A_solto && num_solto) begin
                    ESTADO <= ENVIA_A_NUM; //tudo foi solto e confirmado
                end else if(!A_solto && num_solto) begin
                    ESTADO <= VARREDURA_A;
                end else begin
                    ESTADO <= AGUARDA_SOLTURA_A_NUM;
                end
            end

            ENVIA_A_NUM:begin
                digitos_value.digits <= { {18{4'hF}}, 4'hA, num_salvo }; // F...FAn
                digitos_valid        <= 1'b1;
                cont_soltura         <= 100; // ambos ja estao soltos
                ESTADO               <= LIMPEZA;
            end

            FUNCAO_SO_A: begin
                digitos_value.digits <= { {19{4'hF}}, 4'hA }; // F...FA
                digitos_valid        <= 1'b1;
                cont_soltura         <= 100; // A já está solto
                ESTADO               <= LIMPEZA;
            end
            
            FUNCAO_ESPECIAL: begin
                if (tecla_salva == 4'hF) begin
                    digitos_value.digits <= { {18{4'hF}}, 4'hA, 4'hB };
                    digitos_valid        <= 1'b1;
                    cont_soltura         <= 0; // Esperará soltar no AGUARDANDO
                    ESTADO               <= LIMPEZA;
                end else begin
                    temp             <= 101; // 100 ciclos já contados no DEBOUNCE
                    cont_soltura     <= 0;
                    cont_debounce_A  <= 0;
                    num_invalido_esp <= 1'b0;
                    ESTADO           <= AGUARDA_ESPECIAL;
                end
            end

            AGUARDA_ESPECIAL: begin
                if (!num_invalido_esp) begin
                    if (cont_debounce_A == 0) begin
                        if (tecla_valida && tecla_atual <= 4'h9) begin
                            linha_num_A     <= lin_d2;
                            col_num_A       <= (tecla_atual == 4'h1 || tecla_atual == 4'h4 || tecla_atual == 4'h7) ? 4'b1000 :
                                               (tecla_atual == 4'h2 || tecla_atual == 4'h5 || tecla_atual == 4'h8 || tecla_atual == 4'h0) ? 4'b0100 : 4'b0010;
                            cont_debounce_A <= 1;
                        end
                    end else begin
                        if (pino_num_A_solto)
                            cont_debounce_A <= 0; // Quique/ruído no número: descarta
                        else if (cont_debounce_A >= 99)
                            num_invalido_esp <= 1'b1;
                        else
                            cont_debounce_A <= cont_debounce_A + 1;
                    end
                end

                if (cont_soltura == 0) begin
                    temp <= temp + 1;
                    if (tecla_salva_solta) cont_soltura <= 1;
                end else begin
                    if (lin_d2 == linha_salva && !tecla_salva_solta) begin
                        cont_soltura <= 0;
                        temp         <= temp + cont_soltura + 1;
                    end else begin
                        cont_soltura <= cont_soltura + 1;
                    end
                end

                if (cont_soltura >= 99) begin
                    if (temp >= 5000 && !num_invalido_esp) begin
                        ESTADO <= VARREDURA_ESPECIAL;
                    end else begin
                        time_out     <= 100;
                        cont_soltura <= 0;
                        ESTADO       <= VARREDURA;
                    end
                end else begin
                    ESTADO <= AGUARDA_ESPECIAL;
                end
            end

            VARREDURA_ESPECIAL: begin
                digitos_value.digits <= { {19{4'hF}}, tecla_salva };
                digitos_valid        <= 1'b1;
                cont_soltura         <= 100;
                ESTADO               <= LIMPEZA;
            end

            PROCESSO_DE_CONFIRMACAO: begin
                digitos_valid <= 1'b1;
                cont_soltura  <= 0;
                ESTADO        <= LIMPEZA;
            end
            
            LIMPEZA: begin
                digitos_valid <= 1'b0;
                digitos_value <= '1;   // Limpa o barramento para 20 x F
                buffer        <= 1'b0; // Marca buffer como vazio
                time_out      <= 0;
                if (cont_soltura >= 100) begin
                    cont_soltura <= 0;
                    ESTADO       <= VARREDURA; 
                end else begin
                    ESTADO       <= AGUARDANDO;
                end
            end

            AGUARDANDO: begin
                if (cont_soltura == 0) begin
                    if (tecla_salva_solta) cont_soltura <= 1;
                end 
                else begin
                    if (lin_d2 == linha_salva && !tecla_salva_solta)
                        cont_soltura <= 0;
                    else
                        cont_soltura <= cont_soltura + 1;
                end

                if (cont_soltura >= 99) begin
                    cont_soltura <= 0;
                    time_out     <= 0;
                    ESTADO       <= VARREDURA; 
                end else begin
                    ESTADO       <= AGUARDANDO;
                end
            end

            TIMEOUT: begin
                digitos_value.digits <= {20{4'hE}};
                digitos_valid        <= 1'b1;
                cont_soltura         <= 100; // nao ha tecla física para soltar
                ESTADO               <= LIMPEZA;
            end

            default: begin
                ESTADO <= VARREDURA;
            end
    
        endcase
    end
        end

endmodule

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

    logic       porta_fechada;
    logic       btn_int_deb;
    logic       btn_blq_deb;
    logic       btn_cfg_deb;

    assign porta_fechada = sensor_contato;
    assign btn_int_deb   = botao_interno;
    assign btn_blq_deb   = botao_bloqueio;
    assign btn_cfg_deb   = botao_config;

    logic       btn_int_ant = 1'b0;
    logic       btn_blq_ant = 1'b0;
    logic       btn_cfg_ant = 1'b0;

    logic       ev_btn_interno;
    logic       ev_btn_bloqueio_subida;
    logic       ev_btn_config;

    assign ev_btn_interno         = btn_int_deb && !btn_int_ant;
    assign ev_btn_bloqueio_subida = btn_blq_deb && !btn_blq_ant;
    assign ev_btn_config          = btn_cfg_deb && !btn_cfg_ant;

    setupPac_t   params_op           = SETUP_DEFAULT;
    logic        nao_perturbe        = 1'b0;
    logic [3:0]  cont_usos_visitante = 4'd0;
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

        num_digitos = 5'd0;
        fim_digitos = 1'b0;
        for (int i = 0; i < 20; i++) begin
            if (!fim_digitos && (digitos_value.digits[i] <= 4'h9))
                num_digitos = num_digitos + 5'd1;
            else
                fim_digitos = 1'b1;
        end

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

    always @(posedge clk) begin
        if (rst) begin
            if (cont_rst < 14'd10000)
                cont_rst <= cont_rst + 14'd1;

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

        else if (cont_rst > 14'd0) begin
            if (cont_rst < 14'd5000) begin
            end else if (cont_rst < 14'd10000) begin
                params_op.senha_usuario     <= {8{SENHA_VAZIA}};
                params_op.senha_visitante   <= SENHA_VAZIA;
                params_op.visitante_usos    <= 4'd0;
                params_op.visitante_recarga <= 1'b0;
            end else begin
                params_op    <= SETUP_DEFAULT;
                nao_perturbe <= 1'b0;
            end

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

module setup (
    input  logic        clk,            // 1 kHz (1 ciclo = 1 ms)
    input  logic        rst,
    input  logic        setup_on,       // vem do Operacional
    input  digitosPac_t digitos_value,
    input  logic        digitos_valid,
    output logic        display_en,
    output bcdPac_t     bcd_pac,
    output setupPac_t   data_setup_new, // cópia de parâmetros do Setup
    output logic        data_setup_ok
);
  
    typedef enum logic [4:0] {
        MENU_00         = 5'd0,  // Qual menu? (1 a 15 + *)
        MENU_01         = 5'd1,  // Ativar bip (0 ou 1 + *)
        MENU_02         = 5'd2,  // Tempo do bip (5 a 60 s + *)
        MENU_03         = 5'd3,
        MENU_04         = 5'd4,  // Senha master (4 a 12 dígitos + *)
        MENU_05         = 5'd5,  // Senha usuário 1
        MENU_06         = 5'd6,  // Senha usuário 2
        MENU_07         = 5'd7,  // Senha usuário 3
        MENU_08         = 5'd8,  // Senha usuário 4
        MENU_09         = 5'd9,  // Senha usuário 5
        MENU_10         = 5'd10, // Senha usuário 6
        MENU_11         = 5'd11, // Senha usuário 7
        MENU_12         = 5'd12, // Senha usuário 8
        MENU_13         = 5'd13,
        MENU_14         = 5'd14, // Usos do visitante (0 a 9 + *)
        MENU_15         = 5'd15,
        PARADO          = 5'd16, // Setup inativo (setup_on == 0)
        SAIDA_HANDSHAKE = 5'd17
    } estado_setup_t;

    estado_setup_t ESTADO = PARADO;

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

    logic       ev_timeout;
    logic       ev_hash;
    logic       ev_perfil;
    logic       ev_letra;
    logic       ev_asterisco;
    logic       fim_digitos;
    logic [4:0] num_digitos;
    logic [6:0] val_2dig;
    logic [5:0] tempo_saturado; // Valor saturado entre 5 e 60
    logic       houve_toque;
    senhaPac_t  senha_formatada;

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

        num_digitos = 5'd0;
        fim_digitos = 1'b0;
        for (int i = 0; i < 20; i++) begin
            if (!fim_digitos && (digitos_value.digits[i] <= 4'h9))
                num_digitos = num_digitos + 5'd1;
            else
                fim_digitos = 1'b1;
        end

        if (num_digitos == 5'd0)
            val_2dig = 7'd0;
        else if (num_digitos == 5'd1)
            val_2dig = {3'd0, digitos_value.digits[0]};
        else
            val_2dig = ({3'd0, digitos_value.digits[1]} * 7'd10) + {3'd0, digitos_value.digits[0]};

        if (val_2dig < 7'd5)
            tempo_saturado = 6'd5;
        else if (val_2dig > 7'd60)
            tempo_saturado = 6'd60;
        else
            tempo_saturado = val_2dig[5:0];

        for (int i = 0; i < 12; i++) begin
            if (i < num_digitos)
                senha_formatada.digits[i] = digitos_value.digits[i];
            else
                senha_formatada.digits[i] = 4'hF;
        end

        houve_toque = (digitos_valid && !ev_timeout) ||
                      (!digitos_valid && (digitos_value != digitos_ant) &&
                       (digitos_value.digits != {20{4'hF}}) &&
                       (digitos_value.digits != {20{4'hE}}));
    end

    logic [3:0] num_menu_visivel;

    always_comb begin
        num_menu_visivel = ESTADO[3:0];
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
    always @(posedge clk) begin
        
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
        else if (cont_rst > 14'd0) begin
            if (cont_rst < 14'd5000) begin
                params_reg <= base_rst;
            end 
            else if (cont_rst < 14'd10000) begin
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

module display (
    input  bcdPac_t    bcd_op,    // do Operacional
    input  logic       en_op,     // display_en do Operacional
    input  bcdPac_t    bcd_setup, // do Setup
    input  logic       en_setup,  // display_en do Setup
    output logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);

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
