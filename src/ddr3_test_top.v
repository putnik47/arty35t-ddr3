`timescale 1ns / 1ps

// Bring-up тест DDR3 на Arty A7-35T: используем встроенный в MIG
// self-checking traffic generator (example_top.v из сгенерированного
// MIG IP) вместо собственного FSM поверх native-интерфейса — это
// готовый, верифицированный AMD/Xilinx тестер записи/чтения, а не
// hand-rolled логика, которую пришлось бы отлаживать вслепую на
// таком тонком по таймингам блоке.
//
// Тактирование: MIG сконфигурирован с "System Clock: No Buffer" —
// это значит, что sys_clk_i/clk_ref_i должны прийти УЖЕ забуференными
// снаружи (не через IBUF), поэтому мы сами гоним 100 МГц через MMCM:
// sys_clk_i = 166.667 МГц (= 1/TimePeriod из mig.prj, 3000 пс = 333.33 МГц
// памяти / 2), clk_ref_i = 200 МГц (стандартный REFCLK для IDELAYCTRL
// на 7-series, годится независимо от частоты sys_clk_i).
module ddr3_test_top (
    input  wire CLK100MHZ,
    input  wire ck_rst,           // кнопка сброса платы, активна в 0

    output wire [3:0] led,
    output wire        uart_rxd_out,
    input  wire        uart_txd_in,

    inout  wire [15:0] ddr3_dq,
    inout  wire [1:0]  ddr3_dqs_n,
    inout  wire [1:0]  ddr3_dqs_p,
    output wire [13:0] ddr3_addr,
    output wire [2:0]  ddr3_ba,
    output wire        ddr3_ras_n,
    output wire        ddr3_cas_n,
    output wire        ddr3_we_n,
    output wire        ddr3_reset_n,
    output wire [0:0]  ddr3_ck_p,
    output wire [0:0]  ddr3_ck_n,
    output wire [0:0]  ddr3_cke,
    output wire [0:0]  ddr3_cs_n,
    output wire [1:0]  ddr3_dm,
    output wire [0:0]  ddr3_odt
);

    // ---------------------------------------------------------------
    // Тактирование: 100 МГц -> 166.667 МГц (sys_clk_i) + 200 МГц (clk_ref_i)
    // VCO = 100 * 10.0 / 1 = 1000 МГц; 1000/6 = 166.667; 1000/5 = 200
    // ---------------------------------------------------------------
    wire clk_sys_unbuf, clk_ref_unbuf, clk_fb_unbuf, clk_fb;
    wire mmcm_locked;
    wire sys_clk_i, clk_ref_i;

    MMCME2_BASE #(
        .CLKIN1_PERIOD    (10.0),
        .CLKFBOUT_MULT_F  (10.0),
        .DIVCLK_DIVIDE    (1),
        .CLKOUT0_DIVIDE_F (6.0),
        .CLKOUT1_DIVIDE   (5),
        .STARTUP_WAIT     ("FALSE")
    ) u_mmcm (
        .CLKIN1   (CLK100MHZ),
        .CLKFBIN  (clk_fb),
        .CLKFBOUT (clk_fb_unbuf),
        .CLKOUT0  (clk_sys_unbuf),
        .CLKOUT1  (clk_ref_unbuf),
        .CLKOUT2  (), .CLKOUT3 (), .CLKOUT4 (), .CLKOUT5 (), .CLKOUT6 (),
        .LOCKED   (mmcm_locked),
        .PWRDWN   (1'b0),
        .RST      (!ck_rst)   // кнопка сброса платы (активна в 0) -> пересчёт/перезапуск теста
    );

    BUFG u_bufg_fb  (.I(clk_fb_unbuf),  .O(clk_fb));
    BUFG u_bufg_sys (.I(clk_sys_unbuf), .O(sys_clk_i));
    BUFG u_bufg_ref (.I(clk_ref_unbuf), .O(clk_ref_i));

    // ---------------------------------------------------------------
    // Сброс: активный-0 (как требует mig.prj: SysResetPolarity=ACTIVE LOW),
    // держится, пока MMCM не залочился + запас тактов.
    // ---------------------------------------------------------------
    wire sys_rst_n;
    reset_gen #(.HOLD_CYCLES(1_050_000)) u_rst (
        .clk       (CLK100MHZ),
        .locked_in (mmcm_locked),
        .rstn_out  (sys_rst_n)
    );

    // ---------------------------------------------------------------
    // DDR3: пример-дизайн MIG со встроенным traffic generator
    // (example_top.v, сгенерирован из mig.prj — не трогаем руками)
    // ---------------------------------------------------------------
    wire tg_compare_error;
    wire init_calib_complete;

    example_top u_ddr3_test (
        .ddr3_dq      (ddr3_dq),
        .ddr3_dqs_n   (ddr3_dqs_n),
        .ddr3_dqs_p   (ddr3_dqs_p),
        .ddr3_addr    (ddr3_addr),
        .ddr3_ba      (ddr3_ba),
        .ddr3_ras_n   (ddr3_ras_n),
        .ddr3_cas_n   (ddr3_cas_n),
        .ddr3_we_n    (ddr3_we_n),
        .ddr3_reset_n (ddr3_reset_n),
        .ddr3_ck_p    (ddr3_ck_p),
        .ddr3_ck_n    (ddr3_ck_n),
        .ddr3_cke     (ddr3_cke),
        .ddr3_cs_n    (ddr3_cs_n),
        .ddr3_dm      (ddr3_dm),
        .ddr3_odt     (ddr3_odt),

        .sys_clk_i    (sys_clk_i),
        .clk_ref_i    (clk_ref_i),

        .tg_compare_error    (tg_compare_error),
        .init_calib_complete (init_calib_complete),

        .sys_rst      (sys_rst_n)
    );

    // ---------------------------------------------------------------
    // CDC: init_calib_complete/tg_compare_error приходят из домена
    // ui_clk внутри example_top (нам сюда доступа нет) — обычный 2FF
    // синхронизатор в домен CLK100MHZ, плюс защёлка ошибки (чтобы не
    // пропустить короткий импульс и не потерять индикацию после того,
    // как она снимется).
    // ---------------------------------------------------------------
    reg calib_ff1=0, calib_ff2=0;
    reg err_ff1=0, err_ff2=0;
    always @(posedge CLK100MHZ) begin
        calib_ff1 <= init_calib_complete;
        calib_ff2 <= calib_ff1;
        err_ff1   <= tg_compare_error;
        err_ff2   <= err_ff1;
    end

    reg error_latched = 1'b0;
    always @(posedge CLK100MHZ) begin
        if (!sys_rst_n) error_latched <= 1'b0;
        else if (err_ff2) error_latched <= 1'b1;
    end

    assign led = {2'b00, error_latched, calib_ff2};

    // ---------------------------------------------------------------
    // UART: один раз печатаем "CALIB_OK" при калибровке, и (с приоритетом)
    // один раз "TG_ERROR" при первой обнаруженной ошибке. Плюс раз в
    // секунду — символ "." как живой пульс: встроенный traffic generator
    // MIG непрерывно пишет/читает/сверяет ВЕСЬ диапазон адресов чипа
    // (BEGIN_ADDRESS..END_ADDRESS = 0x0000000..0xFFFFFF в example_top.v,
    // что покрывает все 256 МБ), но это никак не видно без индикации —
    // растущая строка точек в PuTTY без единой "TG_ERROR" между ними и
    // есть подтверждение непрерывной успешной работы чтения/записи DDR3.
    // ---------------------------------------------------------------
    reg [7:0] msg_rom [0:20];
    initial begin
        msg_rom[0]="C"; msg_rom[1]="A"; msg_rom[2]="L"; msg_rom[3]="I"; msg_rom[4]="B";
        msg_rom[5]="_"; msg_rom[6]="O"; msg_rom[7]="K"; msg_rom[8]=8'h0D; msg_rom[9]=8'h0A;
        msg_rom[10]="T"; msg_rom[11]="G"; msg_rom[12]="_"; msg_rom[13]="E"; msg_rom[14]="R";
        msg_rom[15]="R"; msg_rom[16]="O"; msg_rom[17]="R"; msg_rom[18]=8'h0D; msg_rom[19]=8'h0A;
        msg_rom[20]=".";
    end

    // тик раз в секунду (100 МГц * 1с)
    reg [26:0] sec_cnt = 27'd0;
    reg        sec_tick = 1'b0;
    always @(posedge CLK100MHZ) begin
        if (sec_cnt == 27'd99_999_999) begin
            sec_cnt  <= 27'd0;
            sec_tick <= 1'b1;
        end else begin
            sec_cnt  <= sec_cnt + 1'b1;
            sec_tick <= 1'b0;
        end
    end

    reg        calib_prev = 1'b0;
    reg        err_prev   = 1'b0;
    reg [4:0]  print_base = 5'd0;
    reg [3:0]  print_len  = 4'd0;   // длина сообщения минус 1
    reg [3:0]  print_idx  = 4'd0;
    reg        printing   = 1'b0;

    reg        uart_dat_we = 1'b0;
    reg  [7:0] uart_dat_di = 8'h0;
    wire       uart_dat_wait;
    wire [31:0] uart_dat_do_unused;
    wire [31:0] uart_div_do_unused;

    // ВАЖНО про reg_dat_wait (см. simpleuart.v):
    //   assign reg_dat_wait = reg_dat_we && (send_bitcnt || send_dummy);
    // Это НЕ "порт занят с прошлого раза" — это "твоя ТЕКУЩАЯ попытка
    // записи именно в этом такте отклонена, потому что UART ещё занят".
    // Протокол: держать reg_dat_we=1 и reg_dat_di неизменными, пока
    // reg_dat_wait не станет 0 в такте, где reg_dat_we уже 1 — только
    // тогда байт реально принят. Первая версия проверяла !uart_dat_we
    // ПЕРЕД тем как выставить запрос, из-за чего reg_dat_wait всегда
    // читался как 0 (он завязан на reg_dat_we&&...), и следующий байт
    // "отправлялся" уже через такт — реально же UART ещё жевал предыдущий
    // байт, поэтому все байты кроме самого первого молча терялись
    // (в PuTTY была видна только "C").
    always @(posedge CLK100MHZ) begin
        calib_prev  <= calib_ff2;
        err_prev    <= error_latched;

        if (!printing && !uart_dat_we) begin
            if (error_latched && !err_prev) begin
                print_base  <= 5'd10; print_len <= 4'd9; print_idx <= 4'd0; printing <= 1'b1;
                uart_dat_we <= 1'b1;  uart_dat_di <= msg_rom[10];
            end else if (calib_ff2 && !calib_prev) begin
                print_base  <= 5'd0; print_len <= 4'd9; print_idx <= 4'd0; printing <= 1'b1;
                uart_dat_we <= 1'b1; uart_dat_di <= msg_rom[0];
            end else if (sec_tick && calib_ff2 && !error_latched) begin
                print_base  <= 5'd20; print_len <= 4'd0; print_idx <= 4'd0; printing <= 1'b1;
                uart_dat_we <= 1'b1;  uart_dat_di <= msg_rom[20];
            end
        end else if (printing && uart_dat_we && !uart_dat_wait) begin
            // текущий байт принят UART-ом на этом такте
            if (print_idx == print_len) begin
                printing    <= 1'b0;
                uart_dat_we <= 1'b0;
            end else begin
                print_idx   <= print_idx + 1'b1;
                uart_dat_di <= msg_rom[print_base + print_idx + 1'b1];
                // uart_dat_we остаётся 1 — это уже запрос на СЛЕДУЮЩИЙ байт
            end
        end
        // else (uart_dat_we==1 && uart_dat_wait==1): UART ещё занят,
        // держим текущий запрос как есть, ничего не меняем
    end

    simpleuart #(
        .DEFAULT_DIV(868)  // 100 МГц / 115200 бод
    ) u_uart (
        .clk         (CLK100MHZ),
        .resetn      (sys_rst_n),
        .ser_tx      (uart_rxd_out),
        .ser_rx      (uart_txd_in),
        .reg_div_we  (4'b0),
        .reg_div_di  (32'h0),
        .reg_div_do  (uart_div_do_unused),
        .reg_dat_we  (uart_dat_we),
        .reg_dat_re  (1'b0),
        .reg_dat_di  ({24'h0, uart_dat_di}),
        .reg_dat_do  (uart_dat_do_unused),
        .reg_dat_wait(uart_dat_wait)
    );

endmodule
