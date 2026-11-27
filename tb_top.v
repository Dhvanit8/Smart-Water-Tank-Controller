module tb_top;

    logic clk = 0;
    logic reset;
    logic s_low, s_med, s_high, source_empty;
    logic pump_on, alarm;

    int err_count = 0;

    // Clock
    always #5 clk = ~clk;

    // DUT
    water_tank_ctrl dut (.*);

    // ---------------- TRANSACTION CLASS ----------------
    class tank_tx;
        rand logic s_low, s_med, s_high;
        rand logic source_empty;

        constraint valid_levels {
            s_high -> (s_med && s_low);
            s_med  -> s_low;
        }
    endclass

    // ---------------- COVERAGE ----------------
    covergroup tank_cg @(posedge clk);
        option.per_instance = 1;

        WATER_LEVEL: coverpoint {s_high, s_med, s_low} {
            bins empty     = {3'b000};
            bins low_only  = {3'b001};
            bins half_full = {3'b011};
            bins full      = {3'b111};
        }

        DRY_RUN: coverpoint source_empty;
        PUMP:    coverpoint pump_on;
        ALARM:   coverpoint alarm;

        SAFETY_CHECK: cross DRY_RUN, ALARM;

        ILLEGAL_PUMPING: cross DRY_RUN, PUMP {
            illegal_bins bad =
                binsof(DRY_RUN) intersect {1} &&
                binsof(PUMP) intersect {1};
        }
    endgroup

    // ---------------- FSM SCOREBOARD ----------------
    typedef enum logic [1:0] {IDLE, PUMPING, FAULT} state_t;
    state_t exp_state, next_exp_state;

    logic expected_pump;

    // State tracking
    always_ff @(posedge clk) begin
        if (reset)
            exp_state <= IDLE;
        else
            exp_state <= next_exp_state;
    end

    // Expected behavior
    always_comb begin
        next_exp_state = exp_state;
        expected_pump = 0;

        if (source_empty || (s_high && !s_med) || (s_med && !s_low)) begin
            next_exp_state = FAULT;
        end else begin
            case (exp_state)
                IDLE: begin
                    if (!s_low) next_exp_state = PUMPING;
                end

                PUMPING: begin
                    expected_pump = 1;
                    if (s_high) next_exp_state = IDLE;
                end

                FAULT: begin
                    if (!s_low) next_exp_state = PUMPING;
                    else next_exp_state = IDLE;
                end
            endcase
        end
    end

    // ---------------- CHECKER ----------------
    always_ff @(negedge clk) begin
        if (!reset) begin
            if (pump_on !== expected_pump) begin
                $error("Mismatch @%0t | Exp=%b Act=%b",
                        $time, expected_pump, pump_on);
                err_count++;
            end
        end
    end

    // ---------------- SMART MONITOR ----------------
    logic prev_alarm, prev_source, prev_pump, prev_exp;

    always @(posedge clk) begin
        if (!reset) begin
            if (alarm !== prev_alarm ||
                source_empty !== prev_source ||
                pump_on !== prev_pump ||
                expected_pump !== prev_exp) begin

                $display("T=%0t | SrcEmpty=%b | Tank={H:%b M:%b L:%b} | Pump=%b | ExpPump=%b | Alarm=%b",
                         $time, source_empty, s_high, s_med, s_low,
                         pump_on, expected_pump, alarm);
            end

            prev_alarm  <= alarm;
            prev_source <= source_empty;
            prev_pump   <= pump_on;
            prev_exp    <= expected_pump;
        end
    end

    // ---------------- MAIN ----------------
    initial begin
        tank_tx tx = new();
        tank_cg cg = new();

        // Waveform dump
        $dumpfile("tank_dump.vcd");
        $dumpvars(0, tb_top);

        $display("------ SIMULATION START ------");

        // Reset
        reset = 1;
        s_low = 1; s_med = 1; s_high = 1; source_empty = 0;

        repeat (2) @(negedge clk);
        reset = 0;

        // Random test
      repeat (75) begin
            @(negedge clk);
            assert(tx.randomize());

            s_low  = tx.s_low;
            s_med  = tx.s_med;
            s_high = tx.s_high;
            source_empty = tx.source_empty;
        end

        @(negedge clk);

        // Report
        $display("\n------ FINAL REPORT ------");
        if (err_count == 0)
            $display("SCOREBOARD: PASS");
        else
            $display("SCOREBOARD: FAIL (%0d errors)", err_count);

        $display("COVERAGE: %0.2f%%", cg.get_inst_coverage());

        $finish;
    end

endmodule
