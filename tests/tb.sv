`include "game_config.svh"
// Несинтезируемый тестовый стенд игры
module tb;
  reg clk=0, rst=1; always #5 clk=~clk;
  reg [9:0] x=0; reg [8:0] y=0; wire [2:0] rgb;
  wire [7:0] so; wire db; wire [15:0] snd, bcd;
  reg pk=0, rk=0; reg [1:0] lr=0;
  game_top #(.tick_cycles(1000000000), .debounce_cycles(4)) d
   (.clk(clk),.rst(rst),.pause_key(pk),.restart_key(rk),.left_right_keys(lr),.display_on(1'b1),
    .x(x),.y(y),.rgb(rgb),.score_out(so),.debuff_out(db),.sound_out(snd),.score_bcd_out(bcd));
  integer f,i,j,fails=0;
  function [15:0] tobcd(input integer v);
    tobcd={4'((v/1000)%10),4'((v/100)%10),4'((v/10)%10),4'(v%10)};
  endfunction
  task frame(input [8*16-1:0] name);
    begin f=$fopen(name,"w"); $fwrite(f,"P3\n640 480\n1\n");
    for(j=0;j<480;j=j+1) for(i=0;i<640;i=i+1) begin
      @(negedge clk); x=i; y=j; @(posedge clk); #1;
      $fwrite(f,"%0d %0d %0d\n",rgb[2],rgb[1],rgb[0]); end
    $fclose(f); end
  endtask
  task check(input cond, input [8*64-1:0] what);
    begin if(cond) $display("PASS %0s",what); else begin $display("FAIL %0s",what); fails++; end end
  endtask
  // Один игровой шаг
  task gtick; begin @(negedge clk); d.tick_counter = 30'd999999999; @(negedge clk); end endtask
  task clear; integer k; begin for(k=0;k<4;k++) begin d.delay_ticks[k]=200; d.item_y[k]=54; end end endtask
  task put(input integer s, input [3:0] t); begin d.delay_ticks[s]=0; d.item_type[s]=t; d.item_x[s]=d.player_x+16; d.item_y[s]=390; end endtask
  initial begin
    repeat(4) @(negedge clk); rst=0;
    frame("start.ppm");
    rk=1; repeat(12) @(negedge clk); check(d.started && d.lives==3 && d.score==0,"start"); rk=0; repeat(12) @(negedge clk);
    clear; put(0,0); gtick; check(bcd==16'h0001,"apple");
    clear; put(0,2); gtick; check(bcd==16'h0004,"berry");
    clear; put(1,4); gtick; check(bcd==16'h0014,"gold");
    clear; put(3,8); gtick; check(d.shield,"shield_on");
    clear; put(2,5); gtick; check(!d.shield && d.slow_ticks==0,"shield_blocks_leaf");
    clear; put(2,5); gtick; check(d.slow_ticks==300 && db,"leaf_slow");
    d.slow_ticks=0; clear; put(3,8); gtick; clear; put(2,5); put(3,5); gtick; check(!d.shield && d.slow_ticks==300,"two_leaves");
    d.slow_ticks=0; clear; put(3,8); gtick; clear; put(1,6); gtick; check(d.lives==2 && d.shield,"bad_ignores_shield");
    clear; put(3,7); gtick; check(d.lives==3,"heart");
    clear; put(3,7); gtick; check(d.lives==3,"heart_max");
    clear; put(1,6); put(2,6); gtick; check(d.lives==1,"two_bad");
    d.blink_ticks=0; d.popup_ticks=0;
    // Игровой кадр с заданным положением предметов
    clear; d.slow_ticks=0; d.lives=3; d.shield=1; d.player_x=270;
    d.delay_ticks[0]=0; d.item_type[0]=0; d.item_x[0]=90; d.item_y[0]=170;
    d.delay_ticks[1]=0; d.item_type[1]=6; d.item_x[1]=430; d.item_y[1]=240;
    d.delay_ticks[2]=0; d.item_type[2]=5; d.item_x[2]=210; d.item_y[2]=110;
    d.delay_ticks[3]=0; d.item_type[3]=8; d.item_x[3]=350; d.item_y[3]=300;
    frame("play.ppm");
    clear; put(1,6); d.lives=1; gtick; check(d.game_over && d.lives==0,"game_over");
    d.blink_ticks=0; frame("over.ppm");
    pk=1; repeat(12) @(negedge clk); check(!d.paused,"no_pause_after_over"); pk=0; repeat(12) @(negedge clk);
    rk=1; repeat(12) @(negedge clk); check(!d.game_over && d.score==0 && d.best_score==16'h0014,"restart_keeps_record"); rk=0; repeat(12) @(negedge clk);
    pk=1; repeat(12) @(negedge clk); check(d.paused,"pause"); pk=0;

    // Перебор всех входных кодов функций выбора предметов
    begin : sel
      integer k,nh,ns,nl,na,nb,ng; reg [3:0] t;
      nh=0;ns=0;nl=0;na=0;nb=0;ng=0;
      for(k=0;k<4;k++) begin t=d.pick_bonus_or_leaf(k[1:0]); if(t==7) nh++; if(t==8) ns++; if(t==5) nl++; end
      check(nh==1&&ns==1&&nl==2,"bonus_distribution");
      for(k=0;k<32;k++) begin t=d.pick_fruit(k[4:0]); if(t==0) na++; if(t==2) nb++; if(t==4) ng++; end
      check(na==21&&nb==10&&ng==1,"fruit_distribution");
    end
    // Сравнение сумматора BCD с эталоном на случайных данных
    begin : bcdt
      integer k,a,b,r,bad; reg [15:0] res;
      bad=0;
      for(k=0;k<5000;k++) begin
        a={$random}%10000; b={$random}%21; r=(a+b>9999)?9999:a+b;
        res=d.add_bcd(tobcd(a),tobcd(b));
        if(res!==tobcd(r)) bad++;
      end
      check(bad==0,"bcd_random_5000");
    end
    d.score=16'h0019; #1; check(d.level==1,"level_19");
    d.score=16'h0020; #1; check(d.level==2,"level_20");
    d.score=16'h0050; #1; check(d.level==3,"level_50");
    d.score=16'h0100; #1; check(d.level==4,"level_100");
    d.score=16'h0200; #1; check(d.level==5,"level_200");
    // Пауза и замедление игрока на третьем уровне
    d.score=16'h0014; frame("pause.ppm");
    pk=1; repeat(12) @(negedge clk); pk=0; repeat(12) @(negedge clk);
    clear; d.score=16'h0057; d.slow_ticks=220; d.shield=0; d.lives=2; d.facing_left=1; d.player_x=180;
    d.delay_ticks[1]=0; d.item_type[1]=2; d.item_x[1]=420; d.item_y[1]=200;
    d.delay_ticks[3]=0; d.item_type[3]=7; d.item_x[3]=300; d.item_y[3]=130;
    frame("slow.ppm");
    // Сценарий для записи временной диаграммы
    clear; d.slow_ticks=0; d.score=0; d.lives=3;
    $dumpfile("wave.vcd"); $dumpvars(0,tb.clk,tb.d.tick,tb.d.shield,tb.d.slow_ticks,tb.d.lives,tb.d.score);
    gtick; clear; put(3,8); gtick; clear; gtick; put(2,5); gtick; clear; gtick; put(2,5); gtick; clear; gtick; put(1,6); gtick; clear; gtick; put(1,0); gtick; clear; gtick;
    $dumpoff;
    $display("FAILS %0d",fails);
    if (fails != 0) $fatal(1, "Test failed");
    $finish;
  end
endmodule
