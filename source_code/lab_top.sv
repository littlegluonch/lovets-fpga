// EZHIK_3_4 — вывод текущего счёта на индикатор платы Omdazz
`include "config.svh"
`include "game_config.svh"

module lab_top
# (
    parameter  clk_mhz       = 50,
               pixel_mhz     = 25,

               w_key         = 4,
               w_sw          = 8,
               w_led         = 8,
               w_digit       = 8,
               w_gpio        = 100,

               screen_width  = 640,
               screen_height = 480,

               w_red         = 4,
               w_green       = 4,
               w_blue        = 4,

               w_x           = $clog2 ( screen_width  ),
               w_y           = $clog2 ( screen_height ),

               strobe_to_update_xy_counter_width
                   = $clog2 (clk_mhz * 1000 * 1000) - 6
)
(
    input                        clk,
    input                        slow_clk,
    input                        rst,

    input        [w_key   - 1:0] key,
    input        [w_sw    - 1:0] sw,
    output logic [w_led   - 1:0] led,

    output logic [          7:0] abcdefgh,
    output logic [w_digit - 1:0] digit,

    input                        display_on,

    input        [w_x     - 1:0] x,
    input        [w_y     - 1:0] y,

    output logic [w_red   - 1:0] red,
    output logic [w_green - 1:0] green,
    output logic [w_blue  - 1:0] blue,

    input        [         23:0] mic,
    output       [         15:0] sound,

    input                        uart_rx,
    output                       uart_tx,

    inout        [w_gpio  - 1:0] gpio
);

    assign uart_tx  = '1;

    wire [`GAME_RGB_WIDTH - 1:0] rgb;
    wire [7:0]                   score_out;
    wire [15:0]                  score_bcd;
    wire                         debuff_out;

    // Кнопки: 4 — вправо, 3 — влево, 2 — пауза, 1 — старт/перезапуск.
    wire game_rst = rst;

    game_top
    # (
        .clk_mhz                           ( clk_mhz                           ),
        .pixel_mhz                         ( pixel_mhz                         ),
        .screen_width                      ( screen_width                      ),
        .screen_height                     ( screen_height                     ),
        .strobe_to_update_xy_counter_width ( strobe_to_update_xy_counter_width )
    )
    i_game_top
    (
        .clk              ( clk                  ),
        .rst              ( game_rst             ),

        .pause_key        ( key[2]               ),
        .restart_key      ( key[3]               ),
        .left_right_keys  ( { key[1], key[0] }   ),

        .display_on       ( display_on           ),

        .x                ( x                    ),
        .y                ( y                    ),

        .rgb              ( rgb                  ),
        .score_out        ( score_out            ),
        .score_bcd_out    ( score_bcd            ),
        .debuff_out       ( debuff_out           ),
        .sound_out        ( sound                )
    );


    // Динамическая индикация четырёх десятичных цифр счёта.
    // 1 мс на разряд: при 50 МГц это 50 000 тактов.
    localparam integer SCAN_CYCLES = clk_mhz * 1000;
    localparam integer SCAN_WIDTH = (SCAN_CYCLES > 1) ? $clog2(SCAN_CYCLES) : 1;
    reg [SCAN_WIDTH-1:0] scan_counter;
    reg [1:0] scan_index;
    reg [15:0] displayed_score;

    always @(posedge clk or posedge rst)
        if (rst) begin
            scan_counter   <= 0;
            scan_index     <= 0;
            displayed_score <= 0;
        end else if (scan_counter == SCAN_CYCLES-1) begin
            scan_counter <= 0;
            scan_index   <= scan_index + 1'b1;
            // Обновляем все четыре цифры одновременно перед новым циклом.
            if (scan_index == 2'd3)
                displayed_score <= score_bcd;
        end else
            scan_counter <= scan_counter + 1'b1;

    // Разряд 0 — единицы, 1 — десятки, 2 — сотни, 3 — тысячи.
    wire [3:0] current_digit = displayed_score[scan_index*4 +: 4];

    // Порядок сегментов: a,b,c,d,e,f,g,dp. Точка выключена.
    // На уровне lab_top сигнал 1 зажигает сегмент или выбирает разряд.
    // board_specific_top платы Omdazz инвертирует оба сигнала.
    function automatic [7:0] decimal_segments(input [3:0] value);
        case (value)
            4'd0: decimal_segments = 8'b11111100;
            4'd1: decimal_segments = 8'b01100000;
            4'd2: decimal_segments = 8'b11011010;
            4'd3: decimal_segments = 8'b11110010;
            4'd4: decimal_segments = 8'b01100110;
            4'd5: decimal_segments = 8'b10110110;
            4'd6: decimal_segments = 8'b10111110;
            4'd7: decimal_segments = 8'b11100000;
            4'd8: decimal_segments = 8'b11111110;
            4'd9: decimal_segments = 8'b11110110;
            default: decimal_segments = 8'b00000000;
        endcase
    endfunction

    assign abcdefgh = decimal_segments(current_digit);
    assign digit = w_digit'(1'b1) << scan_index;

    assign led   = { debuff_out, 3'b000, score_out[3:0] };

    assign red   = { w_red   { rgb[2] } };
    assign green = { w_green { rgb[1] } };
    assign blue  = { w_blue  { rgb[0] } };

endmodule