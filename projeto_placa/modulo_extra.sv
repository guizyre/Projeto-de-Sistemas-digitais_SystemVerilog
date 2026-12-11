import fechadura_pkg::*;

// 1. Conversor de 7 segmentos (com 15 = apagado e 10 = traço, conforme Seção 5.3)
module segment7( hexa, seg );
	input  [3:0] hexa;
	output reg [6:0] seg;

	always @(hexa)
	begin
		case (hexa) 
			0  : seg = 7'b1000000; // 0
			1  : seg = 7'b1111001; // 1
			2  : seg = 7'b0100100; // 2
			3  : seg = 7'b0110000; // 3
			4  : seg = 7'b0011001; // 4
			5  : seg = 7'b0010010; // 5
			6  : seg = 7'b0000010; // 6
			7  : seg = 7'b1111000; // 7
			8  : seg = 7'b0000000; // 8
			9  : seg = 7'b0010000; // 9
			10 : seg = 7'b0111111; // A -> "-" (COD_TRACO)
			14 : seg = 7'b0000110; // E -> "E" (COD_E)
			15 : seg = 7'b1111111; // F -> Apagado (COD_APAGA)
			default : seg = 7'b1111111; 
		endcase
	end 
endmodule


// 2. Divisor de frequência 50 MHz -> 1 kHz
module divfreq(input reset, clock, output logic clk_i = 0);
	int cont = 0;
	always @(posedge clock or posedge reset) begin
		if(reset) begin
			cont  <= 0;
			clk_i <= 0;
		end
		else begin
			if( cont < 24999 )
				cont <= cont + 1;
			else begin
				clk_i <= ~clk_i;
				cont  <= 0;
			end
		end
	end
endmodule


// 3. Emulador de Operacional + Teclado via Botões/Chaves para testar o Setup isolado
module rdv_setup(
	input  logic        clk,
	input  logic        rst_btn,        // !KEY[0] = Reset
	input  logic        star_btn,       // !KEY[1] = Envia '*' (Confirma dígitos das chaves SW)
	input  logic        hash_btn,       // !KEY[2] = Envia '#' (F...FAB)
	input  logic        cfg_btn,        // !KEY[3] = Abre o Setup (setup_on = 1)
	input  logic [9:0]  sw,             // SW[7:4]=Dezena, SW[3:0]=Unidade, SW[8]=Modo Senha 4 dig, SW[9]=Ver salvos
	input  logic        display_en,
	input  bcdPac_t     bcd_pac,
	input  setupPac_t   data_setup_new,
	input  logic        data_setup_ok,
	output logic        rst_sync,
	output logic        setup_on = 0,
	output digitosPac_t digitos_value,
	output logic        digitos_valid,
	output logic [23:0] rdv,
	output logic [9:0]  leds
);

	logic rst_ff1 = 0;
	setupPac_t reg_salvo = SETUP_DEFAULT;

	// Debounce simples de 50 ms para KEY[1] (*) e KEY[2] (#) gerarem pulso único de 1 ciclo
	logic [6:0] cont_star = 0, cont_hash = 0;
	logic       pulso_star, pulso_hash;

	always_ff @(posedge clk) begin
		rst_ff1  <= rst_btn;
		rst_sync <= rst_ff1;

		// Filtro de botão para KEY[1] (*)
		if (star_btn) begin
			if (cont_star < 7'd50) cont_star <= cont_star + 7'd1;
		end else begin
			cont_star <= 7'd0;
		end

		// Filtro de botão para KEY[2] (#)
		if (hash_btn) begin
			if (cont_hash < 7'd50) cont_hash <= cont_hash + 7'd1;
		end else begin
			cont_hash <= 7'd0;
		end
	end

	assign pulso_star = (cont_star == 7'd49);
	assign pulso_hash = (cont_hash == 7'd49);

	// Monta o barramento digitos_value e o pulso digitos_valid de 1 ciclo:
	// - Se apertar KEY[2] (#): envia F...FAB
	// - Se apertar KEY[1] (*) com SW[8]==0: envia os 2 dígitos de SW[7:4] e SW[3:0] (para Menus 00, 01, 02, 03, 14, 15)
	// - Se apertar KEY[1] (*) com SW[8]==1: envia 4 dígitos repetindo {SW[7:4], SW[3:0], SW[7:4], SW[3:0]} (para Senhas Menus 04 a 13)
	always_comb begin
		digitos_valid = pulso_star || pulso_hash;
		digitos_value = '1; // Preenche tudo com F por padrão

		if (pulso_hash) begin
			digitos_value.digits[1] = 4'hA;
			digitos_value.digits[0] = 4'hB;
		end 
		else if (pulso_star) begin
			if (sw[8]) begin
				// Modo Senha de 4 dígitos (ex: SW[7:0]=0x43 -> envia senha "4343")
				digitos_value.digits[3] = sw[7:4];
				digitos_value.digits[2] = sw[3:0];
				digitos_value.digits[1] = sw[7:4];
				digitos_value.digits[0] = sw[3:0];
			end else begin
				// Modo 1 ou 2 dígitos (se SW[7:4] >= 10, ex: 0xF, envia apenas 1 dígito em SW[3:0])
				digitos_value.digits[1] = sw[7:4];
				digitos_value.digits[0] = sw[3:0];
			end
		end
	end

	// Simula o Operacional: KEY[3] abre o Setup; data_setup_ok salva os dados e fecha
	always_ff @(posedge clk) begin
		if (rst_sync) begin
			setup_on <= 1'b0;
		end
		else if (data_setup_ok) begin
			reg_salvo <= data_setup_new;
			setup_on  <= 1'b0;
		end
		else if (cfg_btn) begin
			setup_on  <= 1'b1;
		end
	end

	// O que mostrar nos 6 displays (HEX5..HEX0):
	// - Com SW[9] == 0 e Setup ativo: HEX5-HEX4 mostram o Menu (do seu setup.sv) e HEX1-HEX0 mostram o que você pôs em SW[7:0]!
	// - Com SW[9] == 1: mostra os tempos salvos (bip_time em HEX5-4, tranca_aut_time em HEX3-2, usos em HEX0)
	always_comb begin
		if (sw[9]) begin
			rdv[23:20] = reg_salvo.bip_time / 6'd10;
			rdv[19:16] = reg_salvo.bip_time % 6'd10;
			rdv[15:12] = reg_salvo.tranca_aut_time / 6'd10;
			rdv[11:08] = reg_salvo.tranca_aut_time % 6'd10;
			rdv[07:04] = 4'hF;
			rdv[03:00] = reg_salvo.visitante_usos;
		end
		else if (display_en) begin
			// HEX5-HEX4 vêm do seu Setup (Menu atual); HEX1-HEX0 ajudam a ver o valor das chaves SW[7:0]
			rdv = {bcd_pac.BCD5, bcd_pac.BCD4, 4'hF, 4'hF, sw[7:4], sw[3:0]};
		end
		else begin
			rdv = 24'hFFFFFF;
		end
	end

	// LEDs vermelhos para acompanhar o teste em tempo real:
	assign leds[9]   = setup_on;
	assign leds[8]   = display_en;
	assign leds[7]   = data_setup_new.bip_status;                         // Menu 01
	assign leds[6]   = data_setup_new.visitante_recarga;                  // Menu 14
	assign leds[5]   = (data_setup_new.senha_usuario[1] != SENHA_VAZIA);  // Menu 05
	assign leds[4]   = (data_setup_new.senha_visitante  != SENHA_VAZIA);  // Menu 13
	assign leds[3:0] = data_setup_new.visitante_usos;                     // Menu 14

endmodule
```[cite: 2, 4]