`include "game_config.svh"

module game_master_fsm_1_regular_state_encoded
(
    input      clk,
    input      rst,

    input      start_key,
    input      win_score_reached,
    input      hit_pinecone,

    output logic init_game,
    output logic enable_gameplay,

    output logic end_of_game_timer_start,
    output logic game_won,

    input      end_of_game_timer_running
);

    localparam [1:0] STATE_START = 0,
                     STATE_PLAY  = 1,
                     STATE_END   = 2;

    logic [1:0] state, d_state;
    logic       d_init_game;
    logic       d_enable_gameplay;
    logic       d_end_of_game_timer_start;
    logic       d_game_won;

    always_comb
    begin
        d_state                   = state;
        d_init_game               = 1'b0;
        d_enable_gameplay         = 1'b0;
        d_end_of_game_timer_start = 1'b0;
        d_game_won                = game_won;

        case (state)
        STATE_START:
        begin
            d_init_game = 1'b1;
            d_game_won  = 1'b0;
            d_state     = STATE_PLAY;
        end

        STATE_PLAY:
        begin
            d_enable_gameplay = 1'b1;

            if (win_score_reached)
            begin
                d_game_won                = 1'b1;
                d_end_of_game_timer_start = 1'b1;
                d_state                   = STATE_END;
            end
            else if (hit_pinecone)
            begin
                d_game_won                = 1'b0;
                d_end_of_game_timer_start = 1'b1;
                d_state                   = STATE_END;
            end
        end

        STATE_END:
        begin
            if (! end_of_game_timer_running || start_key)
                d_state = STATE_START;
        end

        default: d_state = STATE_START;
        endcase
    end

    always_ff @ (posedge clk or posedge rst)
        if (rst)
        begin
            state                   <= STATE_START;
            init_game               <= 1'b0;
            enable_gameplay         <= 1'b0;
            end_of_game_timer_start <= 1'b0;
            game_won                <= 1'b0;
        end
        else
        begin
            state                   <= d_state;
            init_game               <= d_init_game;
            enable_gameplay         <= d_enable_gameplay;
            end_of_game_timer_start <= d_end_of_game_timer_start;
            game_won                <= d_game_won;
        end

endmodule
