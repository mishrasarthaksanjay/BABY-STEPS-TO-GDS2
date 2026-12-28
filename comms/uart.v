module uart_top#(
    parameter integer BAUD_RATE=115_200,
    parameter integer CLK=50_000_000
)(clk,rst,tx_start,tx_data,tx,tx_busy,rx,rx_data,rx_valid,rx_err);
  input wire tx_start,clk,rst;
  input wire [7:0] tx_data;
  output wire tx,tx_busy;
  input wire rx;
  output wire [7:0]rx_data;
  output wire rx_err,rx_valid;
  wire tick16;

  baudgen #(
      .BAUD_RATE(BAUD_RATE),
      .CLK(CLK)
  ) u_baud (
      .clk(clk),
      .rst(rst),
      .tick16(tick16)
  );

  uart_tx u_tx (
      .clk(clk),
      .rst(rst),
      .tick16(tick16),
      .tx_start(tx_start),
      .tx_data(tx_data),
      .tx_busy(tx_busy),
      .tx(tx)
  );

  uart_rx u_rx (
      .clk(clk),
      .rst(rst),
      .tick16(tick16),
      .rx(rx),
      .rx_data(rx_data),
      .rx_err(rx_err),
      .rx_valid(rx_valid)
  );
endmodule

//baud gen
module baudgen#(
    parameter integer BAUD_RATE=115_200,
    parameter integer CLK=50_000_000
)(clk,rst,tick16);
  input wire clk,rst;
  output reg tick16;
  localparam integer DIVISOR =CLK/(BAUD_RATE*16) ;
  localparam integer CNT=$clog2(DIVISOR);
  reg[CNT-1:0] cnt;
  always @(posedge clk or negedge rst)
  begin
    if(!rst)begin
        cnt<={CNT{1'b0}};
        tick16<=1'b0;
    end
    else if (cnt==DIVISOR-1)begin
        cnt<={CNT{1'b0}};
        tick16<=1'b1; 
    end
    else begin
        cnt<=cnt+1'b1;
        tick16<=1'b0;
    end
  end
endmodule

//standard 8n1 uart mod
module uart_tx (
    clk,rst,tick16,tx_start,tx_data,tx_busy,tx
);
    input wire clk,rst,tick16,tx_start;
    input wire [7:0] tx_data;
    output wire tx_busy;
    output reg tx;
    localparam [1:0]S_IDLE=2'd0, S_START=2'd1,S_DATA=2'd2,S_END=2'd3;
    reg[1:0]state;
    reg[3:0]tick_cnt;
    reg[2:0]idx;
    reg[7:0]register;
    assign tx_busy=(state!=S_IDLE);
    always@(posedge clk or negedge rst) begin
        if(!rst)begin
            state<=S_IDLE;
            tick_cnt<=4'd0;
            idx<=3'd0;
            register<=8'd0;
            tx<=1'b1;
        end
        else begin
            case(state)
            S_IDLE:begin
                tx<=1'b1;
                tick_cnt<=4'd0;
                if(tx_start)begin
                    register<=tx_data;
                    idx<=3'd0;
                    state<=S_START;
                end
            end
            S_START:begin
                tx<=1'b0;
                if(tick16)begin
                    if(tick_cnt==4'd15)begin
                       tick_cnt<=4'd0;
                       state<=S_DATA;  
                    end
                    else begin
                        tick_cnt<=tick_cnt+4'd1;
                    end
                end
            end
            S_DATA:begin
                tx<=register[idx];
                if(tick16)begin
                    if(tick_cnt==4'd15)begin
                        tick_cnt<=4'd0;
                        if(idx==3'd7)begin
                            state<=S_END;
                        end
                        else begin
                            idx<=idx+3'd1;
                        end
                    end
                    else begin
                        tick_cnt<=tick_cnt+4'd1;
                    end
                end
            end
            S_END:begin
                tx<=1'b1;
                if(tick16)begin
                    if(tick_cnt==4'd15)begin
                        tick_cnt<=4'd0;
                        state<=S_IDLE;
                    end
                    else begin
                        tick_cnt<=tick_cnt+4'd1;
                    end
                end
            end
            endcase
        end
    end   
endmodule

module uart_rx (
    clk,rst,tick16,rx,rx_data,rx_err,rx_valid
);
    input  wire       clk;
    input  wire       rst;
    input  wire       tick16;
    input  wire       rx;
    output reg  [7:0] rx_data;
    output reg        rx_valid;
    output reg        rx_err;
    localparam [1:0] IDLE=2'd0,START=2'd1,DATA=2'd2,END=2'd3;
    reg [1:0] sync;
    reg[1:0] state;
    reg [3:0]tick_cnt;
    reg[2:0]idx;
    reg[7:0]register;
    wire rx_s=sync[1];
    always@(posedge clk or negedge rst)begin
        if(!rst) sync<=2'b11;
        else sync<={sync[0],rx};
    end
    always@(posedge clk or negedge rst) begin
        if(!rst)begin
            state        <= IDLE;
            tick_cnt     <= 4'd0;
            idx      <= 3'd0;
            register    <= 8'd0;
            rx_data      <= 8'd0;
            rx_valid     <= 1'b0;
            rx_err <= 1'b0;
        end
        else begin
            rx_valid<=1'b0;
            rx_err<=1'b0;
            case (state)
               IDLE:begin
                  tick_cnt<=4'd0;
                  if(rx_s==1'b0)begin
                    state<=START;
                  end
               end
               START:begin
                if(tick16)begin
                    if(tick_cnt==4'd7)begin
                        if(rx_s==1'b0)begin
                            tick_cnt<=4'd0;
                            idx<=3'd0;
                            state<=DATA;
                        end
                        else begin
                            state<=IDLE;
                        end
                    end
                    else begin
                        tick_cnt<=tick_cnt+4'd1;
                    end
                end
               end
               DATA:begin
                if(tick16)begin
                    if(tick_cnt==4'd15)begin
                        tick_cnt<=4'd0;
                        register[idx]<=rx_s;
                        if(idx==3'd7)begin
                            state<=END;
                        end
                        else begin
                            idx<=idx+3'd1;
                        end
                    end
                    else begin
                        tick_cnt<=tick_cnt+4'd1;
                    end
                end
               end
               END:begin
                if(tick16)begin
                    if(tick_cnt==4'd15)begin
                        tick_cnt<=4'd0;
                        state<=IDLE;
                        if(rx_s==1'b1)begin
                            rx_data<=register;
                            rx_valid<=1'b1;
                        end
                        else begin
                            rx_err<=1'b1;
                        end
                    end
                    else begin
                        tick_cnt<=tick_cnt+4'd1;
                    end
                end
               end
            endcase
        end
    end    
endmodule
