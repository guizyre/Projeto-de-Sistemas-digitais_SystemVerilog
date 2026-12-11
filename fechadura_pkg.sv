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
