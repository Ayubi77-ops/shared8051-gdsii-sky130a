

`timescale 1ns/1ps
module shared8051(
    input wire clk, rst, run,
    input wire host_we,
    input wire [6:0] host_addr,
    input wire [7:0] host_wdata,
    output wire [7:0] host_rdata,
    input wire host_prog_we,
    input wire [4:0] host_prog_addr,
    input wire [7:0] host_prog_data,
    output wire [15:0] dbg_pc,
    output wire [7:0] dbg_a, dbg_b, dbg_psw,
    output reg retire, fault,
    output wire done
);
    // 17 microstates (5-bit). OPERAND2 is the extra state for the
    // 3-byte MOV direct,#imm (75H): FETCH, DECODE, OPERAND (direct
    // address), OPERAND2 (immediate), EXEC (write).
    localparam [4:0] FETCH=0, DECODE=1, OPERAND=2, EXEC=3,
        MOV_DATA=4, ALU_EXEC=5, BRANCH=6,
        MUL0=7, MUL1=8, MUL2=9, MUL3=10, MUL4=11, MUL5=12,
        MUL6=13, MUL7=14, MUL_COMMIT=15, OPERAND2=16;
    reg [4:0] state;
    reg [15:0] pc;
    reg [7:0] a,b,ir,operand,operand2,t,y;
    reg [15:0] x,p;
    reg cy,ac,ov;

    reg [15:0] alu_x,alu_y;
    wire [15:0] alu_z;
    wire c4,c8,c16;
    // ONE adder instance: PC, ADD, INC, DEC, and iterative multiply.
    adder16 shared_adder(.x(alu_x),.y(alu_y),.z(alu_z),.c4(c4),.c8(c8),.c16(c16));

    wire [7:0] rom_q,ram_q;
    reg [6:0] ram_addr;
    reg [7:0] ram_d;
    reg ram_we;
    ram128x8 data_ram(.clk(clk),.we(ram_we),.addr(ram_addr),.din(ram_d),.dout(ram_q));
    reg [4:0] prog_addr;
    reg [7:0] prog_d;
    reg prog_we;
    prog_mem_21x8 prog_mem(.clk(clk),.we(prog_we),.addr(prog_addr),.din(prog_d),.dout(rom_q));

    assign dbg_pc=pc; assign dbg_a=a; assign dbg_b=b;
    // PSW subset: CY bit7, AC bit6, OV bit2, P bit0. Bank0 fixed.
    // P is combinational parity of A, so it follows A after every
    // instruction, including MOV/INC/DJNZ (unlike the base Python
    // model, which only recomputes P inside MUL/ADD).
    assign dbg_psw={cy, ac, 3'b000, ov, 1'b0, ^a};
    assign host_rdata=ram_q; // valid for host when run=0
    assign done=(state==FETCH && pc==16'd21 && !fault);

    // Operand MUX: the adder is independent of RAM write-data logic.
    always @* begin
        alu_x=16'd0; alu_y=16'd0;
        if(!rst && run && !done && !fault) begin
            case(state)
                FETCH,OPERAND,OPERAND2: begin alu_x=pc; alu_y=16'd1; end
                ALU_EXEC: begin
                    case(ir)
                        8'h25: begin alu_x={8'd0,a}; alu_y={8'd0,t}; end
                        8'h08,8'h09: begin alu_x={8'd0,t}; alu_y=16'd1; end
                        8'hDA: begin alu_x={8'd0,t}; alu_y=16'h00ff; end
                        default: begin end
                    endcase
                end
                BRANCH: begin alu_x=pc; alu_y={{8{operand[7]}},operand}; end
                MUL0,MUL1,MUL2,MUL3,MUL4,MUL5,MUL6,MUL7: begin
                    alu_x=p; alu_y=y[0]?x:16'd0;
                end
                default: begin end
            endcase
        end
    end

    // Program-memory port mux: host owns it when run=0, CPU when run=1.
    always @* begin
        prog_addr=host_prog_addr; prog_d=host_prog_data; prog_we=1'b0;
        if(!rst && !run) begin
            prog_we=host_prog_we;
        end else if(!rst && run && !done && !fault) begin
            prog_addr=pc[4:0];
        end
    end

    // RAM port mux and enables: host and CPU never own the port simultaneously.
    always @* begin
        ram_addr=host_addr; ram_d=host_wdata; ram_we=1'b0;
        if(!rst && !run) begin
            ram_we=host_we;
        end else if(!rst && run && !done && !fault) begin
            case(state)
                EXEC: begin
                    case(ir)
                      8'hE6,8'h08: ram_addr=7'h00;
                      8'h87,8'h09: ram_addr=7'h01;
                      8'h25: ram_addr=7'h30;
                      8'hDA: ram_addr=7'h02;
                      8'hF5: begin ram_addr=7'h30; ram_d=a; ram_we=(operand==8'h30); end
                      8'h78: begin ram_addr=7'h00; ram_d=operand; ram_we=1'b1; end
                      8'h79: begin ram_addr=7'h01; ram_d=operand; ram_we=1'b1; end
                      8'h7A: begin ram_addr=7'h02; ram_d=operand; ram_we=1'b1; end
                      8'h75: begin ram_addr=operand[6:0]; ram_d=operand2; ram_we=(operand==8'h30); end
                      default: begin end
                    endcase
                end
                MOV_DATA: ram_addr=t[6:0];
                ALU_EXEC: begin
                    case(ir)
                        8'h08,8'h09: begin
                            ram_addr=(ir==8'h08)?7'h00:7'h01;
                            ram_d=alu_z[7:0]; ram_we=1'b1;
                        end
                        8'hDA: begin
                            ram_addr=7'h02; ram_d=alu_z[7:0]; ram_we=1'b1;
                        end
                        default: begin end
                    endcase
                end
                default: begin end
            endcase
        end
    end

    // SEQUENTIAL: all stored state updates at rising edge.
    // RAM and program memory are not cleared by reset; the host loads
    // them using the shared ports before each run.
    always @(posedge clk) begin
        if(rst) begin
            pc<=0; a<=0; b<=0; ir<=0; operand<=0; operand2<=0; t<=0; x<=0; y<=0; p<=0;
            cy<=0; ac<=0; ov<=0; state<=FETCH; retire<=0; fault<=0;
        end else begin
            retire<=0;
            if(run && !done && !fault) begin
                case(state)
                    FETCH: begin ir<=rom_q; pc<=alu_z; state<=DECODE; end
                    DECODE: begin
                        case(ir)
                            8'h87,8'h25,8'hF5,8'hDA,8'h78,8'h79,8'h7A,8'h75: state<=OPERAND;
                            8'hE6,8'hA4,8'h08,8'h09: state<=EXEC;
                            default: fault<=1;
                        endcase
                    end
                    OPERAND: begin
                        operand<=rom_q; pc<=alu_z;
                        state<=(ir==8'h75) ? OPERAND2 : EXEC;
                    end
                    OPERAND2: begin operand2<=rom_q; pc<=alu_z; state<=EXEC; end
                    EXEC: begin
                        case(ir)
                            8'hE6: begin t<=ram_q; state<=MOV_DATA; end
                            8'h87: begin
                                if(operand!=8'hF0) fault<=1;
                                else begin t<=ram_q; state<=MOV_DATA; end
                            end
                            8'hA4: begin x<={8'd0,a}; y<=b; p<=0; state<=MUL0; end
                            8'h25: begin
                                if(operand!=8'h30) fault<=1;
                                else begin t<=ram_q; state<=ALU_EXEC; end
                            end
                            8'h08,8'h09,8'hDA: begin t<=ram_q; state<=ALU_EXEC; end
                            8'hF5: begin
                                if(operand!=8'h30) fault<=1;
                                else begin retire<=1; state<=FETCH; end
                            end
                            8'h78,8'h79,8'h7A: begin retire<=1; state<=FETCH; end
                            8'h75: begin
                                if(operand!=8'h30) fault<=1;
                                else begin retire<=1; state<=FETCH; end
                            end
                            default: fault<=1;
                        endcase
                    end
                    MOV_DATA: begin
                        if(t[7]) fault<=1;
                        else begin
                            if(ir==8'hE6) a<=ram_q;
                            else b<=ram_q;
                            retire<=1;state<=FETCH;
                        end
                    end
                    ALU_EXEC: begin
                        case(ir)
                            8'h25: begin
                                a<=alu_z[7:0]; ac<=c4; cy<=c8;
                                ov<=~(a[7]^t[7]) & (a[7]^alu_z[7]);
                                retire<=1;state<=FETCH;
                            end
                            8'h08,8'h09: begin retire<=1;state<=FETCH; end
                            8'hDA: begin
                                if(|alu_z[7:0]) state<=BRANCH;
                                else begin retire<=1;state<=FETCH; end
                            end
                            default: fault<=1;
                        endcase
                    end
                    BRANCH: begin pc<=alu_z; retire<=1; state<=FETCH; end
                    MUL0,MUL1,MUL2,MUL3,MUL4,MUL5,MUL6,MUL7: begin
                        p<=alu_z; x<={x[14:0],1'b0}; y<={1'b0,y[7:1]};
                        case(state)
                          MUL0: state<=MUL1; MUL1: state<=MUL2; MUL2: state<=MUL3;
                          MUL3: state<=MUL4; MUL4: state<=MUL5; MUL5: state<=MUL6;
                          MUL6: state<=MUL7; MUL7: state<=MUL_COMMIT;
                          default: state<=FETCH;
                        endcase
                    end
                    MUL_COMMIT: begin
                        a<=p[7:0]; b<=p[15:8]; cy<=0; ov<=|p[15:8];
                        // AC retained by model of this subset.
                        retire<=1; state<=FETCH;
                    end
                    default: fault<=1;
                endcase
            end
        end
    end
endmodule
