// Copyright 2018 ETH Zurich and University of Bologna.
// Copyright and related rights are licensed under the Solderpad Hardware
// License, Version 0.51 (the "License"); you may not use this file except in
// compliance with the License.  You may obtain a copy of the License at
// http://solderpad.org/licenses/SHL-0.51. Unless required by applicable law
// or agreed to in writing, software, hardware and materials distributed under
// this License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR
// CONDITIONS OF ANY KIND, either express or implied. See the License for the
// specific language governing permissions and limitations under the License.
//
// Engineer:       Francesco Conti - f.conti@unibo.it
//
// Additional contributions by:
//                 Markus Wegmann - markus.wegmann@technokrat.ch
//
// Design Name:    RISC-V register file
// Project Name:   zero-riscy
// Language:       SystemVerilog
//
// Description:    Register file with 31 or 15x 32 bit wide registers.
//                 Register 0 is fixed to 0. This register file is based on
//                 flip flops.
//

module ariane_regfile_mux #(
    parameter config_pkg::cva6_cfg_t CVA6Cfg       = config_pkg::cva6_cfg_empty,
    parameter int unsigned           DATA_WIDTH    = 32,
    parameter int unsigned           NR_READ_PORTS = 2,
    parameter bit                    ZERO_REG_ZERO = 0
) (
    // clock and reset
    input  logic                                             clk_i,
    input  logic                                             rst_ni,
    // disable clock gates for testing
    input  logic                                             test_en_i,
    // read port
    input  logic [        NR_READ_PORTS-1:0][           4:0] raddr_i,
    output logic [        NR_READ_PORTS-1:0][DATA_WIDTH-1:0] rdata_o,
    // write port
    input  logic [CVA6Cfg.NrCommitPorts-1:0][           4:0] waddr_i,
    input  logic [CVA6Cfg.NrCommitPorts-1:0][DATA_WIDTH-1:0] wdata_i,
    input  logic [CVA6Cfg.NrCommitPorts-1:0]                 we_i,

    input  logic                                             switch_bank_i,

    //cold ports
    input  logic                             [           4:0] raddr_cold_i,
    output logic                             [DATA_WIDTH-1:0] rdata_cold_o,

    // Write cold port W1
    input logic                              [           4:0] waddr_cold_i,
    input logic                              [DATA_WIDTH-1:0] wdata_cold_i,
    input logic                                               we_cold_i,

    output logic [5:0]                                        ctx_reg_hot_write_trace_o
);

  // bank tracking

  logic current_bank_r;
  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      current_bank_r <= 1;
    end else begin
      if (switch_bank_i) begin
        current_bank_r = ~current_bank_r;
      end
    end
  end

  // wires
  logic [  CVA6Cfg.NrRgprPorts-1:0][CVA6Cfg.XLEN-1:0] rdata_0;
  logic [  CVA6Cfg.NrRgprPorts-1:0][             4:0] raddr_pack_0;
  logic [CVA6Cfg.NrCommitPorts-1:0][             4:0] waddr_pack_0;
  logic [CVA6Cfg.NrCommitPorts-1:0][CVA6Cfg.XLEN-1:0] wdata_pack_0;
  logic [CVA6Cfg.NrCommitPorts-1:0]                   we_pack_0;

  logic [  CVA6Cfg.NrRgprPorts-1:0][CVA6Cfg.XLEN-1:0] rdata_1;
  logic [  CVA6Cfg.NrRgprPorts-1:0][             4:0] raddr_pack_1;
  logic [CVA6Cfg.NrCommitPorts-1:0][             4:0] waddr_pack_1;
  logic [CVA6Cfg.NrCommitPorts-1:0][CVA6Cfg.XLEN-1:0] wdata_pack_1;
  logic [CVA6Cfg.NrCommitPorts-1:0]                   we_pack_1;


  // port muxing (rd)
  assign raddr_pack_0 = {raddr_i[CVA6Cfg.NrRgprPorts*5-1:5], 
                         current_bank_r == 0 ? raddr_i[4:0] : raddr_cold_i};
  assign raddr_pack_1 = {raddr_i[CVA6Cfg.NrRgprPorts*5-1:5], 
                         current_bank_r == 1 ? raddr_i[4:0] : raddr_cold_i};

  assign rdata_o      = current_bank_r == 0 ? rdata_0 : rdata_1;
  assign rdata_cold_o = current_bank_r == 0 ? rdata_1 : rdata_0;

  // port muxing (wr)
  assign we_pack_0    = current_bank_r == 0 ? we_i : {0, we_cold_i};
  assign we_pack_1    = current_bank_r == 1 ? we_i : {0, we_cold_i};

  assign waddr_pack_0 = {waddr_i[CVA6Cfg.NrCommitPorts*5-1:5],
                         current_bank_r == 0 ? waddr_i[4:0] : waddr_cold_i};
  assign waddr_pack_1 = {waddr_i[CVA6Cfg.NrCommitPorts*5-1:5],
                         current_bank_r == 1 ? waddr_i[4:0] : waddr_cold_i};
  
  assign wdata_pack_0 = {wdata_i[CVA6Cfg.NrCommitPorts*CVA6Cfg.XLEN-1:CVA6Cfg.XLEN],
                         current_bank_r == 0 ? wdata_i[CVA6Cfg.XLEN-1:0] : wdata_cold_i};
  assign wdata_pack_1 = {wdata_i[CVA6Cfg.NrCommitPorts*CVA6Cfg.XLEN-1:CVA6Cfg.XLEN],
                         current_bank_r == 1 ? wdata_i[CVA6Cfg.XLEN-1:0] : wdata_cold_i};

  // dirty bit tracing
  // TODO: only works with one commit port
  assign ctx_reg_hot_write_trace_o = {
        (current_bank_r == 1) && we_pack_1,
        waddr_pack_1
    };

  // instances
  logic [CVA6Cfg.XLEN-1:0] x3;
  logic [CVA6Cfg.XLEN-1:0] x4;

  ariane_regfile #(
        .CVA6Cfg      (CVA6Cfg),
        .DATA_WIDTH   (DATA_WIDTH),
        .NR_READ_PORTS(NR_READ_PORTS),
        .ZERO_REG_ZERO(ZERO_REG_ZERO)
    ) i_ariane_regfile_0 (
        .clk_i,
        .rst_ni,
        .test_en_i(1'b0),
        .raddr_i  (raddr_pack_0),
        .rdata_o  (rdata_0),
        .waddr_i  (waddr_pack_0),
        .wdata_i  (wdata_pack_0),
        .we_i     (we_pack_0),

        .x3_o(),
        .x4_o(),

        .x3_i(x3),
        .x4_i(x4)
    );

  ariane_regfile #(
        .CVA6Cfg      (CVA6Cfg),
        .DATA_WIDTH   (DATA_WIDTH),
        .NR_READ_PORTS(NR_READ_PORTS),
        .ZERO_REG_ZERO(ZERO_REG_ZERO)
    ) i_ariane_regfile_1 (
        .clk_i,
        .rst_ni,
        .test_en_i(1'b0),
        .raddr_i  (raddr_pack_1),
        .rdata_o  (rdata_1),
        .waddr_i  (waddr_pack_1),
        .wdata_i  (wdata_pack_1),
        .we_i     (we_pack_1),

        .x3_o(x3),
        .x4_o(x4),

        .x3_i(x3),
        .x4_i(x4)
    );

endmodule
