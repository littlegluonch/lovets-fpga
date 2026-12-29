`include "game_config.svh"

// EZHIK_3_8 — баланс щитов, листьев и сердечек.
// Игра на рекорд без конца. Интерфейс lab_top сохранён.
module game_top #(
    parameter clk_mhz = 50,
              pixel_mhz = 25,
              screen_width = 640,
              screen_height = 480,
              w_x = $clog2(screen_width),
              w_y = $clog2(screen_height),
              strobe_to_update_xy_counter_width = 20,
              tick_cycles = (clk_mhz * 1000000) / 60,
              debounce_cycles = clk_mhz * 20000
)(
    input clk, rst, pause_key, restart_key,
    input [1:0] left_right_keys,
    input display_on,
    input [w_x-1:0] x,
    input [w_y-1:0] y,
    output [`GAME_RGB_WIDTH-1:0] rgb,
    output [7:0] score_out,
    output debuff_out,
    output [15:0] sound_out,
    output [15:0] score_bcd_out
);
    localparam integer HUD_H = 52, GROUND_H = 40;
    localparam integer HEDGE_W = 64, HEDGE_H = 48, ITEM_W = 32, ITEM_H = 32;
    localparam integer HEDGE_Y = screen_height - GROUND_H - HEDGE_H;
    localparam integer ITEM_BOTTOM = screen_height - GROUND_H - ITEM_H;
    localparam integer MAX_PLAYER_X = screen_width-HEDGE_W;
    localparam integer TCW = (tick_cycles > 1) ? $clog2(tick_cycles) : 1;

    reg [TCW-1:0] tick_counter;
    wire tick = (tick_counter == tick_cycles-1);
    always @(posedge clk or posedge rst)
        if (rst) tick_counter <= 0;
        else if (tick) tick_counter <= 0;
        else tick_counter <= tick_counter + 1'b1;

    // Двухтриггерные синхронизаторы для трёх кнопок.
    reg [2:0] keys_meta, keys_sync;
    // Подавление дребезга кнопки 2: одно нажатие — одно действие.
    localparam integer DBW = debounce_cycles > 1 ? $clog2(debounce_cycles) : 1;
    reg [DBW-1:0] debounce_count;
    reg stable_pause, pause_previous;
    wire pause_press = stable_pause && !pause_previous;
    always @(posedge clk or posedge rst)
        if (rst) begin
            keys_meta <= 0; keys_sync <= 0;
            debounce_count <= 0; stable_pause <= 0; pause_previous <= 0;
        end else begin
            keys_meta <= {pause_key,left_right_keys};
            keys_sync <= keys_meta;
            pause_previous <= stable_pause;
            if (keys_sync[2] == stable_pause)
                debounce_count <= 0;
            else if (debounce_count == debounce_cycles-1) begin
                stable_pause <= keys_sync[2];
                debounce_count <= 0;
            end else debounce_count <= debounce_count + 1'b1;
        end

    // Кнопка 1 перезапускает раунд без сброса рекорда.
    reg restart_meta, restart_sync, stable_restart, restart_previous;
    reg [DBW-1:0] restart_count;
    wire restart_press = stable_restart && !restart_previous;
    always @(posedge clk or posedge rst)
        if (rst) begin
            restart_meta <= 0; restart_sync <= 0; restart_count <= 0;
            stable_restart <= 0; restart_previous <= 0;
        end else begin
            restart_meta <= restart_key;
            restart_sync <= restart_meta;
            restart_previous <= stable_restart;
            if (restart_sync == stable_restart)
                restart_count <= 0;
            else if (restart_count == debounce_cycles-1) begin
                stable_restart <= restart_sync;
                restart_count <= 0;
            end else restart_count <= restart_count+1'b1;
        end

    wire [15:0] random;
    game_random random_generator (clk, rst, random);

    // Слоты: фрукты, смешанный поток, опасности, бонусы/листья.
    localparam [3:0] APPLE=0, BERRY=2, GOLD=4, LEAF=5, BAD=6, HEART=7, SHIELD=8;
    reg [w_x-1:0] player_x;
    reg [w_x-1:0] item_x [0:3];
    reg [w_y-1:0] item_y [0:3];
    reg [3:0] item_type [0:3];
    reg [7:0] delay_ticks [0:3];
    reg [1:0] lives;
    reg game_over, started, paused, facing_left, shield, new_record;
    reg [8:0] slow_ticks;
    reg [6:0] blink_ticks;
    reg [5:0] popup_ticks;
    reg [7:0] popup_bcd;
    reg [w_x-1:0] popup_x;
    reg [1:0] motion_phase;
    reg [15:0] score, best_score;
    reg [13:0] score_binary;

    // Старые пороги уровней: 20, 50, 100 и 200 очков.
    // Уровень зависит только от текущего счёта, без ожидания 45 секунд.
    wire [2:0] level = (score >= 16'h0200) ? 3'd5 :
                       (score >= 16'h0100) ? 3'd4 :
                       (score >= 16'h0050) ? 3'd3 :
                       (score >= 16'h0020) ? 3'd2 : 3'd1;
    wire [2:0] stage = level-1'b1;
    // Число исходов из восьми для гнилого яблока во втором потоке:
    // 2, 3, 4, 5, 5 по уровням. Первый поток остаётся фруктовым.
    wire [2:0] bad_threshold = (level>=4)?3'd5:(level+3'd1);

    // Скорость в четвертях пикселя за игровой такт.
    // Добавка по уровням: 0; 0,5; 1; 1,75; 2,5 пикселя за такт.
    // Дробная часть реализована пропуском/добавлением шага в 4 фазы.
    function [3:0] item_fall_step(
        input [3:0] item_kind,
        input [2:0] difficulty,
        input [1:0] phase
    );
        reg [4:0] quarter_speed;
        begin
            case (item_kind)
                LEAF:   quarter_speed = 5'd2; // 0,50
                SHIELD: quarter_speed = 5'd3; // 0,75
                HEART:  quarter_speed = 5'd4; // 1,00
                APPLE:  quarter_speed = 5'd5; // 1,25
                BERRY:  quarter_speed = 5'd6; // 1,50
                BAD:    quarter_speed = 5'd7; // 1,75
                GOLD:   quarter_speed = 5'd8; // 2,00
                default:quarter_speed = 5'd4;
            endcase
            case (difficulty)
                3'd1: quarter_speed = quarter_speed + 5'd2;
                3'd2: quarter_speed = quarter_speed + 5'd4;
                3'd3: quarter_speed = quarter_speed + 5'd7;
                3'd4: quarter_speed = quarter_speed + 5'd10;
                default: quarter_speed = quarter_speed;
            endcase
            item_fall_step = {1'b0,quarter_speed[4:2]} +
                             {3'b0,(phase < quarter_speed[1:0])};
        end
    endfunction

    wire [3:0] move_step=(slow_ticks!=0)?4'd2:4'd6;
    wire [w_x:0] right_step = {1'b0,player_x} + move_step;

    function [3:0] pick_fruit(input [4:0] r);
        begin
            if(r==0) pick_fruit=GOLD;
            else if(r<=10) pick_fruit=BERRY;
            else pick_fruit=APPLE;
        end
    endfunction
    // 25% сердечек, 25% щитов, 50% листьев.
    function [3:0] pick_bonus_or_leaf(input [1:0] r);
        case (r)
            2'b00: pick_bonus_or_leaf=HEART;
            2'b01: pick_bonus_or_leaf=SHIELD;
            default: pick_bonus_or_leaf=LEAF;
        endcase
    endfunction

    function [3:0] fruit_points(input [3:0] t);
        begin
            case(t)
                APPLE:fruit_points=1;
                BERRY:fruit_points=3;
                GOLD:fruit_points=10;
                default:fruit_points=0;
            endcase
        end
    endfunction
    function [w_x-1:0] spawn_x(input [8:0] r);
        reg [10:0] pos;
        begin
            pos=16+{2'b0,r}+{5'b0,r[8:3]};
            if(pos>screen_width-ITEM_W-8) pos=screen_width-ITEM_W-8;
            spawn_x=pos;
        end
    endfunction
    function [7:0] small_bcd(input [6:0] v);
        reg [3:0] tens;
        reg [6:0] ones;
        begin
            if(v>=80) begin tens=8; ones=v-80; end
            else if(v>=70) begin tens=7; ones=v-70; end
            else if(v>=60) begin tens=6; ones=v-60; end
            else if(v>=50) begin tens=5; ones=v-50; end
            else if(v>=40) begin tens=4; ones=v-40; end
            else if(v>=30) begin tens=3; ones=v-30; end
            else if(v>=20) begin tens=2; ones=v-20; end
            else if(v>=10) begin tens=1; ones=v-10; end
            else begin tens=0; ones=v; end
            small_bcd={tens,ones[3:0]};
        end
    endfunction
    function [15:0] add_bcd(input [15:0] old, input [7:0] delta);
        reg [4:0] a,b,c,d;
        reg carry;
        begin
            a={1'b0,old[3:0]}+{1'b0,delta[3:0]};
            carry=(a>=10); if(carry) a=a-10;
            b={1'b0,old[7:4]}+{1'b0,delta[7:4]}+carry;
            carry=(b>=10); if(carry) b=b-10;
            c={1'b0,old[11:8]}+carry;
            carry=(c>=10); if(carry) c=c-10;
            d={1'b0,old[15:12]}+carry;
            add_bcd=(d>=10)?16'h9999:{d[3:0],c[3:0],b[3:0],a[3:0]};
        end
    endfunction
    wire [3:0] hit;
    genvar g;
    generate for(g=0;g<4;g=g+1) begin: collisions
        assign hit[g]=(delay_ticks[g]==0) &&
            ({1'b0,item_x[g]} < ({1'b0,player_x}+HEDGE_W-4)) &&
            (({1'b0,item_x[g]}+ITEM_W-4) > ({1'b0,player_x}+4)) &&
            ({1'b0,item_y[g]} < HEDGE_Y+HEDGE_H-4) &&
            (({1'b0,item_y[g]}+ITEM_H-4) > HEDGE_Y+4);
    end endgenerate
    // Гнилые яблоки могут появляться в двух независимых потоках.
    wire bad_catch_1=hit[1] && item_type[1]==BAD;
    wire bad_catch_2=hit[2] && item_type[2]==BAD;
    wire bad_catch=bad_catch_1 || bad_catch_2;
    // Листья могут появляться в основном и бонусном потоках.
    wire leaf_catch_2=hit[2] && item_type[2]==LEAF;
    wire leaf_catch_3=hit[3] && item_type[3]==LEAF;
    wire leaf_catch=leaf_catch_2 || leaf_catch_3;
    wire heart_catch=hit[3] && item_type[3]==HEART;
    wire shield_catch=hit[3] && item_type[3]==SHIELD;
    // Гнилое яблоко отнимает жизнь; щит защищает только от листа.
    wire loss=bad_catch;
    wire leaf_blocked=leaf_catch && (shield || shield_catch);
    // Один щит блокирует один лист; второй одновременный лист замедляет.
    wire leaf_unblocked=leaf_catch && (!leaf_blocked || (leaf_catch_2 && leaf_catch_3));
    wire [4:0] value0=hit[0]?{1'b0,fruit_points(item_type[0])}:5'd0;
    wire [4:0] value1=hit[1]?{1'b0,fruit_points(item_type[1])}:5'd0;
    wire [4:0] base_points=value0+value1;
    wire [6:0] points={2'b0,base_points};
    wire [7:0] delta_bcd=small_bcd(points);
    wire [15:0] score_next=add_bcd(score,delta_bcd);
    wire [14:0] binary_sum={1'b0,score_binary}+points;
    wire [2:0] lives_plus={1'b0,lives}+heart_catch;
    // Если пойманы два гнилых яблока, каждое отнимает жизнь.
    // Насыщение на нуле исключает переполнение при последней жизни.
    wire [2:0] damage={2'b0,bad_catch_1}+{2'b0,bad_catch_2};
    wire [2:0] lives_after=(damage>=lives_plus)?3'd0:(lives_plus-damage);
    wire [1:0] lives_next=(lives_after>=3)?2'd3:lives_after[1:0];
    wire active_tick=tick && started && !paused && !game_over && !restart_press && !pause_press;

    integer i;
    always @(posedge clk or posedge rst)
        if(rst) begin
            player_x <= (screen_width-HEDGE_W)/2;
            lives<=3; score<=0; best_score<=0; score_binary<=0;
            game_over<=0; started<=0; paused<=0; new_record<=0;
            slow_ticks<=0;
            shield<=0; facing_left<=0; blink_ticks<=0;
            popup_ticks<=0; popup_bcd<=0; popup_x<=0;
            motion_phase<=0;
            item_x[0]<=110; item_x[1]<=420; item_x[2]<=270; item_x[3]<=520;
            item_type[0]<=APPLE; item_type[1]<=BERRY; item_type[2]<=BAD; item_type[3]<=LEAF;
            for(i=0;i<4;i=i+1) item_y[i]<=HUD_H+2;
            delay_ticks[0]<=0; delay_ticks[1]<=105; delay_ticks[2]<=75; delay_ticks[3]<=210;
        end else if(restart_press) begin
            player_x <= (screen_width-HEDGE_W)/2;
            lives<=3; score<=0; score_binary<=0;
            game_over<=0; started<=1; paused<=0; new_record<=0;
            slow_ticks<=0;
            shield<=0; facing_left<=0; blink_ticks<=0;
            popup_ticks<=0; popup_bcd<=0; popup_x<=0;
            motion_phase<=0;
            item_x[0]<=spawn_x(random[8:0]); item_x[1]<=spawn_x(random[15:7]);
            item_x[2]<=spawn_x(random[10:2]); item_x[3]<=spawn_x(random[13:5]);
            item_type[0]<=APPLE; item_type[1]<=BERRY; item_type[2]<=BAD; item_type[3]<=pick_bonus_or_leaf(random[1:0]);
            for(i=0;i<4;i=i+1) item_y[i]<=HUD_H+2;
            delay_ticks[0]<=0; delay_ticks[1]<=105; delay_ticks[2]<=75; delay_ticks[3]<=210;
        end else if(started && !game_over && pause_press) begin
            paused<=!paused;
        end else if(active_tick) begin
            motion_phase<=motion_phase+1'b1;
            if(keys_sync[1:0]==2'b10) begin
                facing_left<=1;
                player_x<=(player_x<move_step)?0:player_x-move_step;
            end else if(keys_sync[1:0]==2'b01) begin
                facing_left<=0;
                player_x<=(right_step>MAX_PLAYER_X)?MAX_PLAYER_X:right_step;
            end
            if(leaf_unblocked) slow_ticks<=300;
            else if(slow_ticks!=0) slow_ticks<=slow_ticks-1'b1;
            if(leaf_blocked) shield<=0;
            else if(shield_catch) shield<=1;

            lives<=lives_next;
            if(lives_next==0) game_over<=1;
            if(loss) blink_ticks<=60;
            else if(blink_ticks!=0) blink_ticks<=blink_ticks-1'b1;

            if(points!=0) begin
                score<=score_next;
                score_binary<=(binary_sum>=9999)?14'd9999:binary_sum[13:0];
                if(score_next>best_score) begin best_score<=score_next; new_record<=1; end
                popup_ticks<=45; popup_bcd<=delta_bcd; popup_x<=player_x;
            end else if(popup_ticks!=0) popup_ticks<=popup_ticks-1'b1;

            for(i=0;i<4;i=i+1) begin
                if(delay_ticks[i]!=0) delay_ticks[i]<=delay_ticks[i]-1'b1;
                else if(hit[i] || item_y[i]>=ITEM_BOTTOM) begin
                    item_y[i]<=HUD_H+2;
                    case(i)
                        0:begin item_x[i]<=spawn_x(random[8:0]); item_type[i]<=pick_fruit(random[15:11]); delay_ticks[i]<=((level>=3)?8'd18:8'd30)+random[3:0]; end
                        1:begin
                            item_x[i]<=spawn_x(random[15:7]);
                            // Опасные предметы становятся чаще с каждым уровнем.
                            item_type[i]<=(random[2:0]<bad_threshold) ?
                                          BAD:pick_fruit(random[7:3]);
                            delay_ticks[i]<=35+random[11:8];
                        end
                        2:begin
                            item_x[i]<=spawn_x(random[10:2]);
                            // 7 из 8 на уровнях 1–2, 15 из 16 на уровнях 3–5.
                            item_type[i]<=((level>=3)?(|random[15:12]):(|random[15:13]))?BAD:LEAF;
                            delay_ticks[i]<=8+random[11:9];
                        end
                        3:begin
                            item_x[i]<=spawn_x(random[13:5]);
                            // Щиты теперь так же редки, как сердца.
                            item_type[i]<=pick_bonus_or_leaf(random[1:0]);
                            delay_ticks[i]<=110+random[15:9];
                        end
                    endcase
                end else
                    item_y[i]<=item_y[i]+item_fall_step(item_type[i],stage,motion_phase);
            end
        end

    // Знаковый прямоугольный PCM-сигнал для звукового интерфейса платы.
    localparam integer TONE_W=$clog2(clk_mhz*1000000/400+1);
    reg [TONE_W-1:0] audio_counter;
    reg [5:0] audio_ticks;
    reg [1:0] audio_kind;
    reg audio_phase;
    wire [TONE_W-1:0] audio_limit=(audio_kind==1)?clk_mhz*1000000/1760:
                                 (audio_kind==2)?clk_mhz*1000000/440:
                                                clk_mhz*1000000/1320;
    always @(posedge clk or posedge rst)
        if(rst) begin audio_counter<=0; audio_ticks<=0; audio_kind<=0; audio_phase<=0; end
        else if(restart_press) begin audio_counter<=0; audio_ticks<=0; audio_kind<=0; audio_phase<=0; end
        else begin
            if(active_tick && (bad_catch || leaf_catch || hit[3] || points!=0)) begin
                audio_ticks<=8;
                if(bad_catch || leaf_catch) audio_kind<=2;
                else if(hit[3]) audio_kind<=3;
                else audio_kind<=1;
            end else if(tick && !paused && audio_ticks!=0) audio_ticks<=audio_ticks-1'b1;
            if(audio_ticks==0 || paused) begin audio_counter<=0; audio_phase<=0; end
            else if(audio_counter>=audio_limit) begin audio_counter<=0; audio_phase<=!audio_phase; end
            else audio_counter<=audio_counter+1'b1;
        end
    assign sound_out=(audio_ticks!=0 && !paused)?(audio_phase?16'h0800:16'hf800):16'h0000;
    assign score_out=score_binary[7:0];
    // Четыре десятичные цифры для семисегментного индикатора.
    assign score_bcd_out = score;
    assign debuff_out=(slow_ticks!=0);

    game_mixer #(.screen_width(screen_width),.screen_height(screen_height),.w_x(w_x),.w_y(w_y)) mixer (
        .clk(clk),.rst(rst),.display_on(display_on),.pixel_x(x),.pixel_y(y),.player_x(player_x),
        .item0_x(item_x[0]),.item0_y(item_y[0]),.item0_type(item_type[0]),.item0_visible(delay_ticks[0]==0),
        .item1_x(item_x[1]),.item1_y(item_y[1]),.item1_type(item_type[1]),.item1_visible(delay_ticks[1]==0),
        .item2_x(item_x[2]),.item2_y(item_y[2]),.item2_type(item_type[2]),.item2_visible(delay_ticks[2]==0),
        .item3_x(item_x[3]),.item3_y(item_y[3]),.item3_type(item_type[3]),.item3_visible(delay_ticks[3]==0),
        .score(score),.best_score(best_score),.lives(lives),.level(level),
        .slow_ticks(slow_ticks),
        .shield(shield),.facing_left(facing_left),.blink_ticks(blink_ticks),
        .popup_ticks(popup_ticks),.popup_bcd(popup_bcd),.popup_x(popup_x),
        .new_record(new_record),.game_over(game_over),.started(started),.paused(paused),.rgb(rgb)
    );
endmodule
