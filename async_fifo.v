module async_fifo #(
    parameter DSIZE =8,
    parameter ASIZE =4
) (
   input  wire             winc, wclk, wrst_n,
    input  wire             rinc, rclk, rrst_n,
    input  wire [DSIZE-1:0] wdata,
    output wire [DSIZE-1:0] rdata,
    output wire             wfull,
    output wire             rempty
);

    wire [ASIZE-1:0] waddr, raddr;
    wire [ASIZE:0]   wptr, rptr, wq2_rptr, rq2_wptr;

    sync_r2w #(ASIZE) u_sync_r2w (
        .wq2_rptr (wq2_rptr),
        .rptr     (rptr),
        .wclk     (wclk),
        .wrst_n   (wrst_n)
    );

     sync_w2r #(ASIZE) u_sync_w2r (
        .rq2_wptr (rq2_wptr),
        .wptr     (wptr),
        .rclk     (rclk),
        .rrst_n   (rrst_n)
    );

     fifomem #(DSIZE, ASIZE) u_fifomem (
        .rdata  (rdata),
        .wdata  (wdata),
        .waddr  (waddr),
        .raddr  (raddr),
        .wclken (winc),
        .wfull  (wfull),
        .wclk   (wclk)
    );

    rptr_empty #(ASIZE) u_rptr_empty (
        .rempty   (rempty),
        .raddr    (raddr),
        .rptr     (rptr),
        .rq2_wptr (rq2_wptr),
        .rinc     (rinc),
        .rclk     (rclk),
        .rrst_n   (rrst_n)
    );

    wptr_full #(ASIZE) u_wptr_full (
        .wfull    (wfull),
        .waddr    (waddr),
        .wptr     (wptr),
        .wq2_rptr (wq2_rptr),
        .winc     (winc),
        .wclk     (wclk),
        .wrst_n   (wrst_n)
    );

endmodule
