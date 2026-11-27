module water_tank_ctrl(
    input logic clk,
    input logic reset,
    input logic s_low, s_med, s_high,
    input logic source_empty,
    output logic pump_on,
    output logic alarm
);

    typedef enum logic [1:0] {IDLE, PUMPING, FAULT} state_t;
    state_t state, next_state;

    // Sequential logic (Updates state on clock tick)
    always_ff @(posedge clk or posedge reset) begin
        if (reset) state <= IDLE;
        else       state <= next_state;
    end

    // Combinational logic (Decides what to do next)
    always_comb begin
        next_state = state;
        pump_on = 0;
        alarm = 0;

        // Fault condition: Dry source or broken sensors
        if (source_empty || (s_high && !s_med) || (s_med && !s_low)) begin
            next_state = FAULT;
            alarm = 1;
        end else begin
            case (state)
                IDLE: begin
                    if (!s_low) next_state = PUMPING;
                end

                PUMPING: begin
                    pump_on = 1;
                    if (s_high) next_state = IDLE;
                end

                FAULT: begin
                    // If we reach here, the fault cleared. Decide what to do based on water level.
                    if (!s_low) next_state = PUMPING;
                    else next_state = IDLE;
                end
            endcase
        end
    end

    // --- ASSERTIONS ---
    property p_dry_run;
        @(posedge clk) source_empty |=> !pump_on;
    endproperty
    assert property (p_dry_run) else $error("SVA FAIL: Pump ran while source empty!");

    property p_overflow;
        @(posedge clk) s_high |=> !pump_on;
    endproperty
    assert property (p_overflow) else $error("SVA FAIL: Pump ON during overflow!");

      endmodule
