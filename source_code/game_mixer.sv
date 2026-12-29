// EZHIK_3_7 — исправлены силуэты ёлок.
`include "game_config.svh"

// Формирование цвета пикселя: комбинационная логика и выходной регистр VGA.
// Цвета используют исходный 3-битный интерфейс RGB. Шахматный узор
// создаёт промежуточные оттенки при одном бите на цветовой канал.
module game_mixer #(
    parameter screen_width=640, screen_height=480,
              w_x=$clog2(screen_width), w_y=$clog2(screen_height)
)(
    input clk, rst, display_on,
    input [w_x-1:0] pixel_x, player_x,
    input [w_y-1:0] pixel_y,
    input [w_x-1:0] item0_x,item1_x,item2_x,item3_x,
    input [w_y-1:0] item0_y,item1_y,item2_y,item3_y,
    input [3:0] item0_type,item1_type,item2_type,item3_type,
    input item0_visible,item1_visible,item2_visible,item3_visible,
    input [15:0] score,best_score,
    input [1:0] lives,
    input [2:0] level,
    input [8:0] slow_ticks,
    input shield,facing_left,new_record,
    input [6:0] blink_ticks,
    input [5:0] popup_ticks,
    input [7:0] popup_bcd,
    input [w_x-1:0] popup_x,
    input game_over,started,paused,
    output reg [`GAME_RGB_WIDTH-1:0] rgb
);
    localparam integer GROUND = screen_height-40;
    localparam integer HEDGE_Y = GROUND-48;

    // Русский шрифт 5×7: кодировка CP1251; цифры и пробелы — ASCII.
    function [34:0] glyph(input [7:0] c);
        begin
            case(c)
                8'h30: glyph = 35'b01110100011001110101110011000101110; // 0
                8'h31: glyph = 35'b00100011000010000100001000010001110; // 1
                8'h32: glyph = 35'b01110100010000100010001000100011111; // 2
                8'h33: glyph = 35'b11110000010000101110000010000111110; // 3
                8'h34: glyph = 35'b00010001100101010010111110001000010; // 4
                8'h35: glyph = 35'b11111100001000011110000010000111110; // 5
                8'h36: glyph = 35'b01110100001000011110100011000101110; // 6
                8'h37: glyph = 35'b11111000010001000100010000100001000; // 7
                8'h38: glyph = 35'b01110100011000101110100011000101110; // 8
                8'h39: glyph = 35'b01110100011000101111000010000101110; // 9
                8'h2b: glyph = 35'b00000001000010011111001000010000000; // +
                8'h2d: glyph = 35'b00000000000000011111000000000000000; // -
                8'hc0: glyph = 35'b01110100011000111111100011000110001; // А
                8'hc1: glyph = 35'b11111100001000011110100011000111110; // Б
                8'hc2: glyph = 35'b11110100011000111110100011000111110; // В
                8'hc3: glyph = 35'b11111100001000010000100001000010000; // Г
                8'hc4: glyph = 35'b00110010100101001010010101111110001; // Д
                8'hc5: glyph = 35'b11111100001000011110100001000011111; // Е
                8'ha8: glyph = 35'b01010111111000011110100001000011111; // Ё
                8'hc6: glyph = 35'b10101101010111000100011101010110101; // Ж
                8'hc7: glyph = 35'b01110100010000100110000011000101110; // З
                8'hc8: glyph = 35'b10001100111001110101110011100110001; // И
                8'hc9: glyph = 35'b01010001001000110011101011100110001; // Й
                8'hca: glyph = 35'b10001100101010011000101001001010001; // К
                8'hcb: glyph = 35'b00111010010100101001010011000110001; // Л
                8'hcc: glyph = 35'b10001110111010110101100011000110001; // М
                8'hcd: glyph = 35'b10001100011000111111100011000110001; // Н
                8'hce: glyph = 35'b01110100011000110001100011000101110; // О
                8'hcf: glyph = 35'b11111100011000110001100011000110001; // П
                8'hd0: glyph = 35'b11110100011000111110100001000010000; // Р
                8'hd1: glyph = 35'b01111100001000010000100001000001111; // С
                8'hd2: glyph = 35'b11111001000010000100001000010000100; // Т
                8'hd3: glyph = 35'b10001100011000101111000010001011100; // У
                8'hd4: glyph = 35'b00100011101010110101011100010000100; // Ф
                8'hd5: glyph = 35'b10001100010101000100010101000110001; // Х
                8'hd6: glyph = 35'b10010100101001010010100101111100001; // Ц
                8'hd7: glyph = 35'b10001100011000101111000010000100001; // Ч
                8'hd8: glyph = 35'b10101101011010110101101011010111111; // Ш
                8'hd9: glyph = 35'b10101101011010110101101011111100001; // Щ
                8'hda: glyph = 35'b11000010000100001110010010100101110; // Ъ
                8'hdb: glyph = 35'b10001100011000111001101011010111001; // Ы
                8'hdc: glyph = 35'b10000100001000011110100011000111110; // Ь
                8'hdd: glyph = 35'b11110000010000101111000010000111110; // Э
                8'hde: glyph = 35'b10010101011010111101101011010110010; // Ю
                8'hdf: glyph = 35'b01111100011000101111001010100110001; // Я
                8'h2e: glyph = 35'b00000000000000000000000000000000100; // .
                8'h2f: glyph = 35'b00001000010001000100010001000010000; // /
                default: glyph = 0;
            endcase
        end
    endfunction

    // Упакованные строки выровнены вправо (до 12 символов).
    // scale_shift=1 — пиксель 2×2; 2 — пиксель 4×4.
    function text_pixel(input [95:0] message, input [3:0] count,
                        input integer px, py, bx, by, input scale4);
        reg [6:0] cx;
        reg [2:0] cy,col;
        reg [3:0] ci;
        reg [7:0] ch;
        reg [34:0] bits;
        reg [5:0] bit_index;
        integer step_shift;
        begin
            text_pixel=0;
            step_shift=scale4 ? 2 : 1;
            if (px>=bx && py>=by && px<bx+(count*8<<step_shift)
                && py<by+(7<<step_shift)) begin
                cx=(px-bx)>>step_shift; cy=(py-by)>>step_shift;
                ci=cx[6:3]; col=cx[2:0];
                if (col<5) begin
                    ch=message[(count-1-ci)*8 +: 8];
                    bits=glyph(ch);
                    bit_index=34-cy*5-col;
                    text_pixel=bits[bit_index];
                end
            end
        end
    endfunction

    function [31:0] decimal_text(input [15:0] v);
        begin
            decimal_text={4'h3,v[15:12],4'h3,v[11:8],4'h3,v[7:4],4'h3,v[3:0]};
        end
    endfunction

    function [3:0] hedgehog_pixel(input integer sx,sy);
        reg [63:0] row;
        begin
            row = 0;
            if (sx>=0 && sx<16 && sy>=0 && sy<12) begin
                case(sy)
                    0: row = 64'h0000000000000000;
                    1: row = 64'h000f00f00f000000;
                    2: row = 64'h00ff6ff6ff600000;
                    3: row = 64'h0f66666666660000;
                    4: row = 64'hf666c66c6666f000;
                    5: row = 64'hf66c666666667700;
                    6: row = 64'hf6666666c6677770;
                    7: row = 64'hf66c666666777f70;
                    8: row = 64'hf66666666777777f;
                    9: row = 64'h0f666667777777f0;
                    10: row = 64'h00f777777777ff00;
                    11: row = 64'h000ff0000ff00000;
                    default: row = 0;
                endcase
                hedgehog_pixel = row[(15-sx)*4 +: 4];
            end else hedgehog_pixel=0;
        end
    endfunction

    // Общее ПЗУ спрайтов 11 типов. Для пикселя выбирается один предмет.
    function [3:0] item_pixel(input [3:0] kind,input [2:0] sx,sy);
        reg [31:0] row;
        begin
            case({kind,sy})
                7'd0:row=32'h00040000;
                7'd1:row=32'h00044000;
                7'd2:row=32'h09909900;
                7'd3:row=32'h9aa99990;
                7'd4:row=32'h9a999990;
                7'd5:row=32'h99999990;
                7'd6:row=32'h09999900;
                7'd7:row=32'h00999000;
                7'd16:row=32'h00444000;
                7'd17:row=32'h04444400;
                7'd18:row=32'h09999900;
                7'd19:row=32'h9b999b90;
                7'd20:row=32'h999b9990;
                7'd21:row=32'h09b99900;
                7'd22:row=32'h009b9000;
                7'd23:row=32'h00090000;
                7'd32:row=32'h00040000;
                7'd33:row=32'h00044000;
                7'd34:row=32'h0bb0bb00;
                7'd35:row=32'hb7bbbbb0;
                7'd36:row=32'hb7bbbbb0;
                7'd37:row=32'hbbbbbbb0;
                7'd38:row=32'h0bbbbb00;
                7'd39:row=32'h00bbb000;
                7'd40:row=32'h000000c0;
                7'd41:row=32'h0000ccc0;
                7'd42:row=32'h000ccbc0;
                7'd43:row=32'h00ccbcc0;
                7'd44:row=32'h0ccbcc00;
                7'd45:row=32'h0cbcc000;
                7'd46:row=32'h0cc00000;
                7'd47:row=32'hc0000000;
                7'd48:row=32'h00040000;
                7'd49:row=32'h00040000;
                7'd50:row=32'h0ee0ee00;
                7'd51:row=32'heaeefee0;
                7'd52:row=32'heaefefe0;
                7'd53:row=32'heeeeeee0;
                7'd54:row=32'h0eeaee00;
                7'd55:row=32'h00eee000;
                7'd56:row=32'h00000000;
                7'd57:row=32'h09909900;
                7'd58:row=32'h99999990;
                7'd59:row=32'h99999990;
                7'd60:row=32'h09999900;
                7'd61:row=32'h00999000;
                7'd62:row=32'h00090000;
                7'd63:row=32'h00000000;
                7'd64:row=32'h0dddddd0;
                7'd65:row=32'hd888888d;
                7'd66:row=32'hd8dddd8d;
                7'd67:row=32'hd8dddd8d;
                7'd68:row=32'h0d8dd8d0;
                7'd69:row=32'h00d88d00;
                7'd70:row=32'h000dd000;
                7'd71:row=32'h00000000;
                default:row=0;
            endcase
            item_pixel=row[(7-sx)*4+:4];
        end
    endfunction

    function heart_pixel(input integer px,py,bx,by);
        integer sx,sy;
        reg [6:0] row;
        begin
            heart_pixel=0;
            if(px>=bx && px<bx+28 && py>=by && py<by+28) begin
                sx=(px-bx)>>2; sy=(py-by)>>2;
                case(sy)
                    0:row=7'b0110110;
                    1:row=7'b1111111;
                    2:row=7'b1111111;
                    3:row=7'b1111111;
                    4:row=7'b0111110;
                    5:row=7'b0011100;
                    6:row=7'b0001000;
                    default:row=0;
                endcase
                heart_pixel=row[6-sx];
            end
        end
    endfunction

    // Симметричная ель: три расширяющихся треугольника и ствол.
    // Локальная координата X относится к одной плитке шириной 128.
    function automatic tree(input [6:0] local_x,
                            input [w_y-1:0] y_pos, top);
        reg [6:0] dx;
        reg [w_y-1:0] dy;
        begin
            dx=(local_x>=7'd64)?local_x-7'd64:7'd64-local_x;
            dy=y_pos-top;
            tree=(y_pos>=top && y_pos<GROUND) &&
                 ((dy<58 && dx<=(dy>>1))
              || (dy>=34 && dy<104 && dx<=((dy-26)>>1))
              || (dy>=72 && dy<150 && dx<=((dy-58)>>1))
              || (dy>=135 && dx<7));
        end
    endfunction

    function [2:0] palette(input [4:0] color, input check_pattern, sparse);
        begin
            case(color)
                4'h0:palette=3'b000;
                4'h1:palette=sparse ? 3'b001:3'b000;
                4'h2:palette=check_pattern ? 3'b010:3'b000;
                4'h3:palette=check_pattern ? 3'b011:3'b000;
                4'h4:palette=3'b010;
                4'h5:palette=check_pattern ? 3'b010:3'b011;
                4'h6:palette=check_pattern ? 3'b100:3'b110;
                4'h7:palette=check_pattern ? 3'b110:3'b111;
                4'h8:palette=3'b111;
                4'h9:palette=3'b100;
                4'ha:palette=check_pattern ? 3'b100:3'b000;
                4'hb:palette=3'b110;
                4'hc:palette=check_pattern ? 3'b110:3'b100;
                4'hd:palette=3'b011;
                4'he:palette=check_pattern ? 3'b101:3'b001;
                4'hf:palette=3'b000;
                5'd16:palette=check_pattern ? 3'b011:3'b000;
                5'd17:palette=sparse ? 3'b011:3'b001;
                5'd18:palette=sparse ? 3'b110:3'b000;
                5'd19:palette=sparse ? 3'b101:3'b000;
                5'd20:palette=sparse ? 3'b001:3'b000;
                5'd21:palette=sparse ? 3'b010:3'b000;
                default:palette=0;
            endcase
        end
    endfunction

    wire [w_x:0] ox0={1'b0,pixel_x}-{1'b0,item0_x}, ox1={1'b0,pixel_x}-{1'b0,item1_x},
                  ox2={1'b0,pixel_x}-{1'b0,item2_x}, ox3={1'b0,pixel_x}-{1'b0,item3_x};
    wire [w_y:0] oy0={1'b0,pixel_y}-{1'b0,item0_y}, oy1={1'b0,pixel_y}-{1'b0,item1_y},
                  oy2={1'b0,pixel_y}-{1'b0,item2_y}, oy3={1'b0,pixel_y}-{1'b0,item3_y};
    wire [w_x:0] hx={1'b0,pixel_x}-{1'b0,player_x};
    wire [w_y:0] hy={1'b0,pixel_y}-HEDGE_Y;
    // Бит выбора высоты берётся из ТОЙ ЖЕ смещённой координаты,
    // что и локальный X переднего дерева: границы больше не расходятся.
    wire [7:0] near_tree_pos = pixel_x[7:0] + 8'd50;
    integer px,py,dx,dy;
    reg [4:0] color;
    reg [3:0] sprite_color,art_type;
    reg [2:0] art_sx,art_sy;
    reg [31:0] score_text,best_text;
    reg [95:0] message;
    reg [3:0] message_count,text_color;
    reg large_text;
    integer text_x,text_y,menu_bx,menu_by;
    reg [8:0] bar_ticks;
    integer bar_x;
    always @* begin
        px=pixel_x; py=pixel_y;
        score_text=decimal_text(score); best_text=decimal_text(best_score);
        message=0; message_count=0; text_color=4'h8; large_text=0;
        text_x=0; text_y=0; menu_bx=0; menu_by=0;
        bar_ticks=0; bar_x=0;
        art_type=15; art_sx=0; art_sy=0; sprite_color=0;
        dx=(px>=550)?px-550:550-px; dy=(py>=115)?py-115:115-py;
        // Повторяющийся лес из двух силуэтов; палитра зависит от уровня.
        case(level)
            1:color=5'd16;
            2:color=5'd17;
            3:color=5'd18;
            4:color=5'd19;
            default:color=5'd20;
        endcase
        if(dx<33 && dy<33 && dx+dy<49) color=(level>=4)?4'h8:4'h7;
        if(tree(pixel_x[6:0],pixel_y,(pixel_x[7]?9'd179:9'd155))) color=(level>=4)?4'h3:5'd21;
        if(tree(near_tree_pos[6:0],pixel_y,(near_tree_pos[7]?9'd274:9'd260))) color=4'h2;
        if(py>=GROUND) color=4'h6;
        if(py>=GROUND-5 && py<GROUND+6) color=4'h5;

        // Приоритет предметов: слот 3 выше 2, затем 1 и 0.
        if(item0_visible && ox0<32 && oy0<32) begin art_type=item0_type; art_sx=ox0[4:2]; art_sy=oy0[4:2]; end
        if(item1_visible && ox1<32 && oy1<32) begin art_type=item1_type; art_sx=ox1[4:2]; art_sy=oy1[4:2]; end
        if(item2_visible && ox2<32 && oy2<32) begin art_type=item2_type; art_sx=ox2[4:2]; art_sy=oy2[4:2]; end
        if(item3_visible && ox3<32 && oy3<32) begin art_type=item3_type; art_sx=ox3[4:2]; art_sy=oy3[4:2]; end

        if(hx<64 && hy<48 && (blink_ticks==0 || !blink_ticks[3])) begin
            sprite_color=hedgehog_pixel(facing_left?(15-hx[5:2]):hx[5:2],hy[5:2]);
            if(sprite_color!=0) begin
                art_type=15;
                if(slow_ticks!=0 && sprite_color==4'h6) color=4'hd;
                else color=sprite_color;
            end
        end
        // Очки над пойманным предметом поднимаются по мере убывания таймера.
        if(popup_ticks!=0 && py>=HEDGE_Y-60+popup_ticks && py<HEDGE_Y-46+popup_ticks) begin
            if(popup_bcd[7:4]==0) begin
                message={8'h2b,4'h3,popup_bcd[3:0]}; message_count=2;
            end else begin
                message={8'h2b,4'h3,popup_bcd[7:4],4'h3,popup_bcd[3:0]}; message_count=3;
            end
            if(px>=popup_x+8 && px<popup_x+62) begin color=0; art_type=15; end
            text_x=popup_x+12; text_y=HEDGE_Y-60+popup_ticks; text_color=4'hb;
        end

        if(py>=GROUND+10) begin
            color=4'h1; art_type=15; message_count=0;
            text_y=GROUND+18; text_color=4'hd;
            if(px<160 && slow_ticks!=0) begin
                message=32'hccc5c4cb; message_count=4; text_x=14; /* МЕДЛ */
                bar_ticks=slow_ticks; bar_x=100;
            end else if(px>=480 && shield) begin
                message=24'hd9c8d2; message_count=3; text_x=500; /* ЩИТ */
            end
            if(bar_ticks!=0 && px>=bar_x && px<bar_x+42 && py>=GROUND+17 && py<GROUND+34) color=4'h3;
            if(bar_ticks!=0 && px>=bar_x+2 && px<bar_x+2+(bar_ticks>>3) && py>=GROUND+19 && py<GROUND+32) color=4'hd;
        end

        if(py<52) begin
            color=4'h0; art_type=15; message_count=0;
            if(py>=48) color=4'h5;
            text_y=18;
            if(px<105) begin message=32'hd1d7a8d2; message_count=4; text_x=18; /* СЧЁТ */ end
            else if(px<210) begin message=score_text; message_count=4; text_x=108; text_color=4'hb; end
            else if(px<320) begin message=48'hd0c5caced0c4; message_count=6; text_x=220; /* РЕКОРД */ end
            else if(px<400) begin message=best_text; message_count=4; text_x=325; text_color=4'hb; end
            else if(px<490) begin
                message={24'hd3d020,5'b00110,level}; message_count=4; text_x=407; text_y=18; text_color=4'hd;
            end
            if(px<535) begin if(heart_pixel(px,py,492,10)) color=(lives>=1)?4'h9:4'h3; end
            else if(px<578) begin if(heart_pixel(px,py,535,10)) color=(lives>=2)?4'h9:4'h3; end
            else if(heart_pixel(px,py,578,10)) color=(lives>=3)?4'h9:4'h3;
        end

        if(game_over && px>=112 && px<528 && py>=144 && py<340) begin
            color=4'hb; art_type=15; message_count=0;
            if(px>=116 && px<524 && py>=148 && py<336) color=4'h0;
            if(py>=174 && py<202) begin
                if(new_record) begin message=96'hcdcec2dbc920d0c5caced0c4; message_count=12; text_x=128; /* НОВЫЙ РЕКОРД */ text_color=4'hb; end
                else begin message=80'hcacecdc5d620c8c3d0db; message_count=10; text_x=160; /* КОНЕЦ ИГРЫ */ text_color=4'h9; end
                text_y=174; large_text=1;
            end else if(py>=225 && py<239) begin
                text_y=225;
                if(px<320) begin message=32'hd1d7a8d2; message_count=4; text_x=202; /* СЧЁТ */ text_color=4'h8; end
                else begin message=score_text; message_count=4; text_x=340; text_color=4'hb; end
            end else if(py>=252 && py<266) begin
                text_y=252;
                if(px<320) begin message=48'hd0c5caced0c4; message_count=6; text_x=202; /* РЕКОРД */ text_color=4'h8; end
                else begin message=best_text; message_count=4; text_x=340; text_color=4'hb; end
            end else if(py>=296 && py<310) begin message=64'h3120c7c0cdcec2ce; message_count=8; text_x=256; /* 1 ЗАНОВО */ text_y=296; text_color=4'hd; end
        end

        // Общее ПЗУ спрайтов используется и в русской инструкции.
        if((!started || paused) && !game_over && px>=72 && px<568 && py>=65 && py<421) begin
            color=4'hd; art_type=15; message_count=0; large_text=0;
            if(px>=76 && px<564 && py>=69 && py<417) color=4'h0;
            if(py>=85 && py<113) begin
                if(paused) begin message=40'hcfc0d3c7c0; message_count=5; text_x=242; /* ПАУЗА */ end
                else begin message=80'hcac0ca20c8c3d0c0d2dc; message_count=10; text_x=162; /* КАК ИГРАТЬ */ end
                text_y=85; large_text=1; text_color=4'hb;
            end
            // Порядок чтения: фрукты, опасности, бонусы, управление.
            if(py>=121 && py<135) begin
                if(px<320) begin message=48'hd4d0d3cad2db; message_count=6; text_x=94; /* ФРУКТЫ */ end else begin message=72'hcecfc0d1cdced1d2c8; message_count=9; text_x=330; /* ОПАСНОСТИ */ end
                text_y=121; text_color=4'hd;
            end
            if(px<320) begin
                if(py>=144 && py<176) begin
                    if(px>=94 && px<126) begin art_type=0; art_sx=(px-94)>>2; art_sy=(py-144)>>2; end
                    message=72'hdfc1cbcecace202b31; message_count=9; text_x=134; /* ЯБЛОКО +1 */
                    text_y=153; text_color=4'hb;
                end
                if(py>=180 && py<212) begin
                    if(px>=94 && px<126) begin art_type=2; art_sx=(px-94)>>2; art_sy=(py-180)>>2; end
                    message=88'hcacbd3c1cdc8cac0202b33; message_count=11; text_x=134; /* КЛУБНИКА +3 */
                    text_y=189; text_color=4'hb;
                end
                if(py>=216 && py<248) begin
                    if(px>=94 && px<126) begin art_type=4; art_sx=(px-94)>>2; art_sy=(py-216)>>2; end
                    message=88'hc7cecbced2cec5202b3130; message_count=11; text_x=134; /* ЗОЛОТОЕ +10 */
                    text_y=225; text_color=4'hb;
                end
            end else begin
                if(py>=144 && py<180) begin
                    if(px>=330 && px<362 && py<176) begin art_type=5; art_sx=(px-330)>>2; art_sy=(py-144)>>2; end
                    if(py<161) begin message=48'hcbc8d1d2c8ca; message_count=6; text_x=368; /* ЛИСТИК */ text_y=145; end
                    else begin message=96'hccc5c4cbc5cdcdc5c52035d1; message_count=12; text_x=368; /* МЕДЛЕННЕЕ 5С */ text_y=163; end
                    text_color=4'h8;
                end
                if(py>=192 && py<228) begin
                    if(px>=330 && px<362 && py<224) begin art_type=6; art_sx=(px-330)>>2; art_sy=(py-192)>>2; end
                    if(py<208) begin message=88'hc3cdc8cbcec520dfc1cb2e; message_count=11; text_x=368; /* ГНИЛОЕ ЯБЛ. */ text_y=192; end
                    else begin message=64'h2d3120c6c8c7cddc; message_count=8; text_x=368; /* -1 ЖИЗНЬ */ text_y=210; end
                    text_color=4'h8;
                end
            end
            if(py>=253 && py<267) begin
                message=48'hc1cecdd3d1db; message_count=6; text_x=94; /* БОНУСЫ */ text_y=253; text_color=4'hd;
            end
            if(py>=270 && py<304) begin
                if(px<320) begin
                    if(px>=94 && px<126 && py<302) begin art_type=7; art_sx=(px-94)>>2; art_sy=(py-270)>>2; end
                    message=64'h2b3120c6c8c7cddc; message_count=8; text_x=134; /* +1 ЖИЗНЬ */ text_y=279; text_color=4'h8;
                end else begin
                    if(px>=330 && px<362 && py<302) begin art_type=8; art_sx=(px-330)>>2; art_sy=(py-270)>>2; end
                    if(py<287) begin message=96'hd9c8d220ced220cbc8d1d2c0; message_count=12; text_x=368; /* ЩИТ ОТ ЛИСТА */ text_y=270; end
                    else begin message=40'h3120d0c0c7; message_count=5; text_x=368; /* 1 РАЗ */ text_y=288; end
                    text_color=4'h8;
                end
            end
            if(py>=308 && py<310) color=4'h3;
            if(py>=318 && py<332) begin
                if(px<320) begin message=64'h3120c7c0cdcec2ce; message_count=8; text_x=105; /* 1 ЗАНОВО */ end else begin message=56'h3220cfc0d3c7c0; message_count=7; text_x=337; /* 2 ПАУЗА */ end
                text_y=318; text_color=4'hd;
            end
            if(py>=342 && py<356) begin
                if(px<320) begin message=56'h3320c2cbc5c2ce; message_count=7; text_x=105; /* 3 ВЛЕВО */ end else begin message=64'h3420c2cfd0c0c2ce; message_count=8; text_x=337; /* 4 ВПРАВО */ end
                text_y=342; text_color=4'h8;
            end
            if(py>=365 && py<399) begin
                if(px>=180 && px<460) color=4'h3;
                if(paused) begin message=96'h3220cfd0cec4cecbc6c8d2dc; message_count=12; text_x=224; /* 2 ПРОДОЛЖИТЬ */ end
                else begin message=64'h3120cdc0d7c0d2dc; message_count=8; text_x=256; /* 1 НАЧАТЬ */ end
                text_y=375; text_color=4'hb;
            end
        end

        sprite_color=item_pixel(art_type,art_sx,art_sy);
        if(sprite_color!=0) color=sprite_color;
        if(message_count!=0 && text_pixel(message,message_count,px,py,text_x,text_y,large_text))
            color=text_color;
    end

    always @(posedge clk or posedge rst)
        if(rst) rgb<=0;
        else rgb<=palette(color,pixel_x[0]^pixel_y[0],pixel_x[0]&pixel_y[0]);
endmodule
