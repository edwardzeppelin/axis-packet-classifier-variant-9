------------------------------------------------------------------------------
-- Self-checking TB : AXIS Packet Classifier (variant 09), netlist dut_dcp
-- VHDL-93, Vivado xsim.
--
-- Назначение:
--   * один прогон = весь тест-план T-001 ... T-070;
--   * независимая эталонная модель разбора Ethernet/VLAN/IPv4/IPv6/UDP/TCP;
--   * мониторы выходных потоков, AXI4-Lite и AXIS-протокола;
--   * по-тестовые START/PASS/FAIL с Test ID;
--   * корректное завершение: остановка clock, отключение watchdog.
--
-- Строковые литералы только ASCII (кириллица допустима лишь в комментариях).
------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;
USE ieee.numeric_std.ALL;
USE ieee.math_real.ALL;

ENTITY tb_axis_packet_classifier IS
END ENTITY tb_axis_packet_classifier;

ARCHITECTURE sim OF tb_axis_packet_classifier IS

  CONSTANT C_CLK_PERIOD : TIME    := 10 ns;
  CONSTANT C_MAX_WORDS  : NATURAL := 160;   -- > 128: хвост при overflow
  CONSTANT C_NO_PORT    : NATURAL := 99;
  CONSTANT C_WATCHDOG   : TIME    := 5 ms;
  CONSTANT C_TIMEOUT    : NATURAL := 4000;  -- тактов на AXI-транзакцию
  CONSTANT C_LAST_TEST  : NATURAL := 70;    -- T-001 ... T-070

  TYPE t_axis_word IS RECORD
    data : STD_LOGIC_VECTOR(127 DOWNTO 0);
    keep : STD_LOGIC_VECTOR(15 DOWNTO 0);
    user : STD_LOGIC_VECTOR(15 DOWNTO 0);
    last : STD_LOGIC;
  END RECORD;
  TYPE t_words IS ARRAY (NATURAL RANGE <>) OF t_axis_word;
  CONSTANT C_WORD_IDLE : t_axis_word :=
    (data => (OTHERS => '0'), keep => (OTHERS => '0'),
     user => (OTHERS => '0'), last => '0');

  TYPE t_bytes IS ARRAY (NATURAL RANGE <>) OF STD_LOGIC_VECTOR(7 DOWNTO 0);

  TYPE t_rule IS RECORD
    en    : STD_LOGIC;
    eth_v : STD_LOGIC_VECTOR(15 DOWNTO 0);
    eth_m : STD_LOGIC_VECTOR(15 DOWNTO 0);
    prt_v : STD_LOGIC_VECTOR(7 DOWNTO 0);
    prt_m : STD_LOGIC_VECTOR(7 DOWNTO 0);
    dst_v : STD_LOGIC_VECTOR(15 DOWNTO 0);
    dst_m : STD_LOGIC_VECTOR(15 DOWNTO 0);
    route : STD_LOGIC_VECTOR(1 DOWNTO 0);
    drop  : STD_LOGIC;
    cls   : STD_LOGIC_VECTOR(7 DOWNTO 0);
  END RECORD;
  TYPE t_nat4 IS ARRAY (0 TO 3) OF NATURAL;
  TYPE t_regfile IS ARRAY (NATURAL RANGE <>) OF STD_LOGIC_VECTOR(31 DOWNTO 0);

  TYPE t_hdr IS RECORD
    valid : BOOLEAN;
    et    : STD_LOGIC_VECTOR(15 DOWNTO 0);
    proto : STD_LOGIC_VECTOR(7 DOWNTO 0);
    dport : STD_LOGIC_VECTOR(15 DOWNTO 0);
  END RECORD;

  ---------------- сигналы DUT ----------------
  SIGNAL clk   : STD_LOGIC := '0';
  SIGNAL rst_n : STD_LOGIC := '0';
  SIGNAL s_axi_awaddr  : STD_LOGIC_VECTOR(11 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_axi_awprot  : STD_LOGIC_VECTOR(2 DOWNTO 0)  := (OTHERS => '0');
  SIGNAL s_axi_awvalid : STD_LOGIC := '0';
  SIGNAL s_axi_awready : STD_LOGIC;
  SIGNAL s_axi_wdata   : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_axi_wstrb   : STD_LOGIC_VECTOR(3 DOWNTO 0)  := (OTHERS => '0');
  SIGNAL s_axi_wvalid  : STD_LOGIC := '0';
  SIGNAL s_axi_wready  : STD_LOGIC;
  SIGNAL s_axi_bresp   : STD_LOGIC_VECTOR(1 DOWNTO 0);
  SIGNAL s_axi_bvalid  : STD_LOGIC;
  SIGNAL s_axi_bready  : STD_LOGIC := '0';
  SIGNAL s_axi_araddr  : STD_LOGIC_VECTOR(11 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_axi_arprot  : STD_LOGIC_VECTOR(2 DOWNTO 0)  := (OTHERS => '0');
  SIGNAL s_axi_arvalid : STD_LOGIC := '0';
  SIGNAL s_axi_arready : STD_LOGIC;
  SIGNAL s_axi_rdata   : STD_LOGIC_VECTOR(31 DOWNTO 0);
  SIGNAL s_axi_rresp   : STD_LOGIC_VECTOR(1 DOWNTO 0);
  SIGNAL s_axi_rvalid  : STD_LOGIC;
  SIGNAL s_axi_rready  : STD_LOGIC := '0';
  SIGNAL s_axis_tdata  : STD_LOGIC_VECTOR(127 DOWNTO 0) := (OTHERS => '0');
  SIGNAL s_axis_tkeep  : STD_LOGIC_VECTOR(15 DOWNTO 0)  := (OTHERS => '0');
  SIGNAL s_axis_tuser  : STD_LOGIC_VECTOR(15 DOWNTO 0)  := (OTHERS => '0');
  SIGNAL s_axis_tlast  : STD_LOGIC := '0';
  SIGNAL s_axis_tvalid : STD_LOGIC := '0';
  SIGNAL s_axis_tready : STD_LOGIC;
  SIGNAL m_axis_0_tdata  : STD_LOGIC_VECTOR(127 DOWNTO 0);
  SIGNAL m_axis_0_tkeep  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_0_tuser  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_0_tlast  : STD_LOGIC;
  SIGNAL m_axis_0_tvalid : STD_LOGIC;
  SIGNAL m_axis_0_tready : STD_LOGIC;
  SIGNAL m_axis_1_tdata  : STD_LOGIC_VECTOR(127 DOWNTO 0);
  SIGNAL m_axis_1_tkeep  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_1_tuser  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_1_tlast  : STD_LOGIC;
  SIGNAL m_axis_1_tvalid : STD_LOGIC;
  SIGNAL m_axis_1_tready : STD_LOGIC;
  SIGNAL m_axis_2_tdata  : STD_LOGIC_VECTOR(127 DOWNTO 0);
  SIGNAL m_axis_2_tkeep  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_2_tuser  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_2_tlast  : STD_LOGIC;
  SIGNAL m_axis_2_tvalid : STD_LOGIC;
  SIGNAL m_axis_2_tready : STD_LOGIC;
  SIGNAL m_axis_3_tdata  : STD_LOGIC_VECTOR(127 DOWNTO 0);
  SIGNAL m_axis_3_tkeep  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_3_tuser  : STD_LOGIC_VECTOR(15 DOWNTO 0);
  SIGNAL m_axis_3_tlast  : STD_LOGIC;
  SIGNAL m_axis_3_tvalid : STD_LOGIC;
  SIGNAL m_axis_3_tready : STD_LOGIC;
  SIGNAL m_axis_event_tdata  : STD_LOGIC_VECTOR(31 DOWNTO 0);
  SIGNAL m_axis_event_tkeep  : STD_LOGIC_VECTOR(3 DOWNTO 0);
  SIGNAL m_axis_event_tlast  : STD_LOGIC;
  SIGNAL m_axis_event_tvalid : STD_LOGIC;
  SIGNAL m_axis_event_tready : STD_LOGIC;

  ---------------- управление приёмниками ----------------
  SIGNAL bp_hold : STD_LOGIC_VECTOR(0 TO 4) := (OTHERS => '0'); -- жёсткий 0
  SIGNAL bp_rand : STD_LOGIC_VECTOR(0 TO 4) := (OTHERS => '0'); -- случайные паузы
  SIGNAL man_en  : STD_LOGIC_VECTOR(0 TO 4) := (OTHERS => '0'); -- ручной режим
  SIGNAL man_rdy : STD_LOGIC_VECTOR(0 TO 4) := (OTHERS => '0');
  SIGNAL rdy_drv : STD_LOGIC_VECTOR(0 TO 4) := (OTHERS => '0');

  ---------------- эталон для мониторов ----------------
  SIGNAL exp_port     : NATURAL := C_NO_PORT;
  SIGNAL exp_n        : NATURAL := 0;
  SIGNAL exp_words    : t_words(0 TO C_MAX_WORDS-1) := (OTHERS => C_WORD_IDLE);
  SIGNAL exp_event    : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
  SIGNAL exp_event_en : BOOLEAN := FALSE;
  SIGNAL pkt_seq      : NATURAL := 0;
  SIGNAL mon_data_cnt  : NATURAL := 0;
  SIGNAL mon_event_cnt : NATURAL := 0;

  ---------------- счётчики ошибок (по одному владельцу) ----------------
  SIGNAL err_mon  : NATURAL := 0;
  SIGNAL err_proto : NATURAL := 0;
  SIGNAL err_idle : NATURAL := 0;
  SIGNAL axi_aw_cnt : NATURAL := 0;
  SIGNAL axi_w_cnt  : NATURAL := 0;
  SIGNAL axi_b_cnt  : NATURAL := 0;
  SIGNAL axi_ar_cnt : NATURAL := 0;
  SIGNAL axi_r_cnt  : NATURAL := 0;

  ---------------- завершение и идентификация теста ----------------
  SIGNAL sim_done : STD_LOGIC := '0';
  SIGNAL test_id  : NATURAL := 0;

  ---------------- пакеты-константы ----------------
  -- PC-A: Ethernet + IPv4/IHL=5 + UDP, dst port 0x12B7, 42 байта.
  CONSTANT C_PC_A : t_bytes(0 TO 41) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- PC-B: Ethernet + EtherType 0x88B5, 18 байт.
  CONSTANT C_PC_B : t_bytes(0 TO 17) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"88",X"B5", X"00",X"00",X"00",X"00");

  -- Один тег 0x8100, 46 байт.
  CONSTANT C_VLAN1 : t_bytes(0 TO 45) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Два тега 0x88A8 + 0x8100, 50 байт.
  CONSTANT C_VLAN2 : t_bytes(0 TO 49) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"88",X"A8",X"00",X"00", X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- IPv6/UDP, 62 байта.
  CONSTANT C_V6 : t_bytes(0 TO 61) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"86",X"DD",
    X"60",X"00",X"00",X"00",X"00",X"08",X"11",X"40",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- IPv4 c IHL=6 (24-байтный заголовок), UDP, 48 байт (2 байта payload).
  CONSTANT C_IHL6 : t_bytes(0 TO 47) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00",
    X"46",X"00",X"00",X"22",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"00",X"00",X"00",X"00",
    X"11",X"11",X"12",X"B7",X"00",X"0A",X"00",X"00",
    X"AA",X"BB");

  -- IPv4 protocol=47 (GRE), порт отсутствует, 34 байта.
  CONSTANT C_GRE : t_bytes(0 TO 33) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00",
    X"45",X"00",X"00",X"14",X"00",X"01",X"00",X"00",
    X"40",X"2F",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02");

  -- IPv4 IHL=4 -> невалидный.
  CONSTANT C_BAD_IHL : t_bytes(0 TO 41) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00",
    X"44",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- IPv4 Version=5 -> невалидный.
  CONSTANT C_BAD_VER : t_bytes(0 TO 41) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00",
    X"55",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Только Ethernet-заголовок, EtherType 0x0800, 14 байт -> нет IP.
  CONSTANT C_TRUNC14 : t_bytes(0 TO 13) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00");

  -- PC-A с dst port 0x12C0 (не совпадает с маской 0xFFF0 при значении 0x12B0).
  CONSTANT C_PC_A_C0 : t_bytes(0 TO 41) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"C0",X"00",X"08",X"00",X"00");

  -- Те же пакеты, но с одним тегом 0x8100: парсер обязан обработать их
  -- независимо от логики untagged-кадра. Используются для изоляции
  -- ошибок drop/overflow/счётчиков от ошибки смещения заголовка.
  CONSTANT C_VLAN1_C0 : t_bytes(0 TO 45) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"C0",X"00",X"08",X"00",X"00");

  CONSTANT C_VLAN1_IHL6 : t_bytes(0 TO 51) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"46",X"00",X"00",X"22",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"00",X"00",X"00",X"00",
    X"11",X"11",X"12",X"B7",X"00",X"0A",X"00",X"00", X"AA",X"BB");

  CONSTANT C_VLAN1_GRE : t_bytes(0 TO 37) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"14",X"00",X"01",X"00",X"00",
    X"40",X"2F",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02");

  CONSTANT C_VLAN1_V6 : t_bytes(0 TO 65) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"86",X"DD",
    X"60",X"00",X"00",X"00",X"00",X"08",X"11",X"40",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  CONSTANT C_VLAN1_BAD_IHL : t_bytes(0 TO 45) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"44",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  CONSTANT C_VLAN1_BAD_VER : t_bytes(0 TO 45) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"55",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Ethernet + один тег + EtherType, без IP-заголовка (18 байт).
  CONSTANT C_TRUNC18 : t_bytes(0 TO 17) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00");

  -- Не-IP пакет с одним тегом (EtherType 0x88B5), 22 байта.
  CONSTANT C_VLAN1_B : t_bytes(0 TO 21) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"88",X"B5", X"00",X"00",X"00",X"00");

  -- TCP/UDP-порт: один тег 0x8100, IPv4 IHL=5, Protocol=6, TCP dst port 8080.
  CONSTANT C_TCP_VLAN1 : t_bytes(0 TO 57) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"28",X"00",X"01",X"00",X"00",
    X"40",X"06",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"30",X"39",X"1F",X"90",X"00",X"00",X"00",X"01",
    X"00",X"00",X"00",X"01",X"50",X"02",X"20",X"00",
    X"00",X"00",X"00",X"00");

  -- IPv4 IHL=15 (60-байтный заголовок), один тег 0x8100, UDP dst port 12B7.
  CONSTANT C_IHL15_VLAN1 : t_bytes(0 TO 85) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"4F",X"00",X"00",X"44",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Один тег с TPID 0x88A8.
  CONSTANT C_VLAN1_88A8 : t_bytes(0 TO 45) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"88",X"A8",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Один тег 0x8100 с ненулевым TCI (priority/DEI/VID).
  CONSTANT C_VLAN1_TCI : t_bytes(0 TO 45) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"BE",X"EF", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Два тега 0x8100 + 0x8100, 50 байт.
  CONSTANT C_VLAN2_81_81 : t_bytes(0 TO 49) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- Ethernet II без тегов: 14 и 16 байт, не-IP EtherType 0x88B5.
  CONSTANT C_PC_B14 : t_bytes(0 TO 13) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"88",X"B5");

  CONSTANT C_PC_B16 : t_bytes(0 TO 15) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"88",X"B5", X"00",X"00");

  -- IPv6 с недопустимой Version=5 (байт O=18 равен 0x50).
  CONSTANT C_VLAN1_V6_BADVER : t_bytes(0 TO 65) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"86",X"DD",
    X"50",X"00",X"00",X"00",X"00",X"08",X"11",X"40",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  -- IPv6, присутствуют только 20 из 40 байт заголовка (38 байт всего).
  CONSTANT C_VLAN1_V6_TRUNC : t_bytes(0 TO 37) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"86",X"DD",
    X"60",X"00",X"00",X"00",X"00",X"08",X"11",X"40",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00");

  -- IPv4/UDP, но UDP-заголовок отсутствует: 38 байт (только IP-заголовок).
  CONSTANT C_VLAN1_UDP_TRUNC : t_bytes(0 TO 37) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02");

  -- IPv4/UDP: есть src port и старший байт dst port, младшего нет (41 байт).
  CONSTANT C_VLAN1_UDP_PARTIAL : t_bytes(0 TO 40) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12");

  -- IPv6/TCP: Next Header=6, TCP dst port 0x1F90, 78 байт.
  CONSTANT C_VLAN1_V6_TCP : t_bytes(0 TO 77) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"86",X"DD",
    X"60",X"00",X"00",X"00",X"00",X"14",X"06",X"40",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"30",X"39",X"1F",X"90", X"00",X"00",X"00",X"01",
    X"00",X"00",X"00",X"01", X"50",X"02",X"20",X"00",
    X"00",X"00",X"00",X"00");

  -- IPv6/GRE: Next Header=0x2F, L4-портов нет, 58 байт.
  CONSTANT C_VLAN1_V6_GRE : t_bytes(0 TO 57) := (
    X"02",X"00",X"00",X"00",X"00",X"01", X"02",X"00",X"00",X"00",X"00",X"02",
    X"81",X"00",X"00",X"00", X"86",X"DD",
    X"60",X"00",X"00",X"00",X"00",X"00",X"2F",X"40",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
    X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00");

  -- MAC-адреса не участвуют в выборе правила: тот же IPv4/UDP, другие DA/SA.
  CONSTANT C_VLAN1_MAC2 : t_bytes(0 TO 45) := (
    X"0A",X"0B",X"0C",X"0D",X"0E",X"0F", X"1A",X"1B",X"1C",X"1D",X"1E",X"1F",
    X"81",X"00",X"00",X"00", X"08",X"00",
    X"45",X"00",X"00",X"1C",X"00",X"01",X"00",X"00",
    X"40",X"11",X"00",X"00",X"C0",X"A8",X"01",X"01", X"C0",X"A8",X"01",X"02",
    X"11",X"11",X"12",X"B7",X"00",X"08",X"00",X"00");

  ---------------- hex-печать (фикс. длина, VHDL-93) ----------------
  FUNCTION hex4(v : STD_LOGIC_VECTOR(3 DOWNTO 0)) RETURN STRING IS
    CONSTANT H : STRING(1 TO 16) := "0123456789ABCDEF";
    VARIABLE s : STRING(1 TO 1);
  BEGIN
    s(1) := H(to_integer(unsigned(v))+1);
    RETURN s;
  END;
  FUNCTION hex16(v : STD_LOGIC_VECTOR(15 DOWNTO 0)) RETURN STRING IS
  BEGIN
    RETURN hex4(v(15 DOWNTO 12)) & hex4(v(11 DOWNTO 8)) &
           hex4(v(7 DOWNTO 4))  & hex4(v(3 DOWNTO 0));
  END;
  FUNCTION hex32(v : STD_LOGIC_VECTOR(31 DOWNTO 0)) RETURN STRING IS
  BEGIN
    RETURN hex16(v(31 DOWNTO 16)) & hex16(v(15 DOWNTO 0));
  END;
  FUNCTION hex128(v : STD_LOGIC_VECTOR(127 DOWNTO 0)) RETURN STRING IS
    VARIABLE s : STRING(1 TO 32);
  BEGIN
    FOR i IN 0 TO 7 LOOP
      s(i*4+1 TO i*4+4) := hex16(v(127-16*i DOWNTO 112-16*i));
    END LOOP;
    RETURN s;
  END;

  -- T-001 ... T-070
  FUNCTION tid(id : NATURAL) RETURN STRING IS
    VARIABLE s : STRING(1 TO 5) := "T-000";
    VARIABLE n : NATURAL := id;
  BEGIN
    FOR i IN 5 DOWNTO 3 LOOP
      s(i) := CHARACTER'VAL(48 + n MOD 10);
      n := n / 10;
    END LOOP;
    RETURN s;
  END;

BEGIN

  dut : ENTITY work.dut_dcp
    PORT MAP (
      clk                 => clk,
      rst_n               => rst_n,
      s_axi_awaddr        => s_axi_awaddr,
      s_axi_awprot        => s_axi_awprot,
      s_axi_awvalid       => s_axi_awvalid,
      s_axi_awready       => s_axi_awready,
      s_axi_wdata         => s_axi_wdata,
      s_axi_wstrb         => s_axi_wstrb,
      s_axi_wvalid        => s_axi_wvalid,
      s_axi_wready        => s_axi_wready,
      s_axi_bresp         => s_axi_bresp,
      s_axi_bvalid        => s_axi_bvalid,
      s_axi_bready        => s_axi_bready,
      s_axi_araddr        => s_axi_araddr,
      s_axi_arprot        => s_axi_arprot,
      s_axi_arvalid       => s_axi_arvalid,
      s_axi_arready       => s_axi_arready,
      s_axi_rdata         => s_axi_rdata,
      s_axi_rresp         => s_axi_rresp,
      s_axi_rvalid        => s_axi_rvalid,
      s_axi_rready        => s_axi_rready,
      s_axis_tdata        => s_axis_tdata,
      s_axis_tkeep        => s_axis_tkeep,
      s_axis_tuser        => s_axis_tuser,
      s_axis_tlast        => s_axis_tlast,
      s_axis_tvalid       => s_axis_tvalid,
      s_axis_tready       => s_axis_tready,
      m_axis_0_tdata      => m_axis_0_tdata,
      m_axis_0_tkeep      => m_axis_0_tkeep,
      m_axis_0_tuser      => m_axis_0_tuser,
      m_axis_0_tlast      => m_axis_0_tlast,
      m_axis_0_tvalid     => m_axis_0_tvalid,
      m_axis_0_tready     => m_axis_0_tready,
      m_axis_1_tdata      => m_axis_1_tdata,
      m_axis_1_tkeep      => m_axis_1_tkeep,
      m_axis_1_tuser      => m_axis_1_tuser,
      m_axis_1_tlast      => m_axis_1_tlast,
      m_axis_1_tvalid     => m_axis_1_tvalid,
      m_axis_1_tready     => m_axis_1_tready,
      m_axis_2_tdata      => m_axis_2_tdata,
      m_axis_2_tkeep      => m_axis_2_tkeep,
      m_axis_2_tuser      => m_axis_2_tuser,
      m_axis_2_tlast      => m_axis_2_tlast,
      m_axis_2_tvalid     => m_axis_2_tvalid,
      m_axis_2_tready     => m_axis_2_tready,
      m_axis_3_tdata      => m_axis_3_tdata,
      m_axis_3_tkeep      => m_axis_3_tkeep,
      m_axis_3_tuser      => m_axis_3_tuser,
      m_axis_3_tlast      => m_axis_3_tlast,
      m_axis_3_tvalid     => m_axis_3_tvalid,
      m_axis_3_tready     => m_axis_3_tready,
      m_axis_event_tdata  => m_axis_event_tdata,
      m_axis_event_tkeep  => m_axis_event_tkeep,
      m_axis_event_tlast  => m_axis_event_tlast,
      m_axis_event_tvalid => m_axis_event_tvalid,
      m_axis_event_tready => m_axis_event_tready
    );

  ----------------------------------------------------------------------------
  -- CLOCK: останавливается по sim_done, чтобы Run All завершался.
  ----------------------------------------------------------------------------
  p_clock : PROCESS
  BEGIN
    clk <= '0';
    WHILE sim_done = '0' LOOP
      WAIT FOR C_CLK_PERIOD/2;
      clk <= NOT clk;
    END LOOP;
    WAIT;
  END PROCESS;

  m_axis_0_tready     <= rdy_drv(0);
  m_axis_1_tready     <= rdy_drv(1);
  m_axis_2_tready     <= rdy_drv(2);
  m_axis_3_tready     <= rdy_drv(3);
  m_axis_event_tready <= rdy_drv(4);

  ----------------------------------------------------------------------------
  -- BACKPRESSURE: случайные паузы приёмников + ручной/жёсткий режим.
  -- Базовые seed по тест-плану: 777777 / 888888.
  ----------------------------------------------------------------------------
  p_backpressure : PROCESS
    VARIABLE s1 : POSITIVE := 777777;
    VARIABLE s2 : POSITIVE := 888888;
    VARIABLE r  : REAL;
  BEGIN
    WAIT UNTIL falling_edge(clk);
    FOR i IN 0 TO 4 LOOP
      IF bp_hold(i) = '1' THEN
        rdy_drv(i) <= '0';
      ELSIF man_en(i) = '1' THEN
        rdy_drv(i) <= man_rdy(i);
      ELSIF bp_rand(i) = '1' THEN
        uniform(s1, s2, r);
        IF r < 0.65 THEN rdy_drv(i) <= '1';
        ELSE               rdy_drv(i) <= '0';
        END IF;
      ELSE
        rdy_drv(i) <= '1';
      END IF;
    END LOOP;
  END PROCESS;

  ----------------------------------------------------------------------------
  -- WATCHDOG: завершается вместе с sim_done.
  ----------------------------------------------------------------------------
  p_watchdog : PROCESS
  BEGIN
    WAIT UNTIL sim_done = '1' FOR C_WATCHDOG;
    IF sim_done /= '1' THEN
      REPORT "FAIL watchdog: simulation exceeded " & TIME'IMAGE(C_WATCHDOG) &
             " (possible DUT hang or TB deadlock)" SEVERITY FAILURE;
    END IF;
    WAIT;
  END PROCESS;

  ----------------------------------------------------------------------------
  -- MONITOR: сравнение выходных потоков с эталоном.
  -- TDATA сравнивается только по байтам с TKEEP=1 (IF-02).
  ----------------------------------------------------------------------------
  p_monitor : PROCESS
    TYPE t_bool4 IS ARRAY (0 TO 3) OF BOOLEAN;
    VARIABLE di, ei, last_seq : NATURAL := 0;
    VARIABLE v_err : NATURAL := 0;
    VARIABLE wrong_seen : t_bool4 := (FALSE, FALSE, FALSE, FALSE);

    PROCEDURE fail(msg : STRING) IS
    BEGIN
      v_err := v_err + 1;
      REPORT "FAIL @" & TIME'IMAGE(NOW) & " [mon] " & msg SEVERITY WARNING;
    END;

    FUNCTION data_ok(a, b : STD_LOGIC_VECTOR(127 DOWNTO 0);
                     keep : STD_LOGIC_VECTOR(15 DOWNTO 0)) RETURN BOOLEAN IS
      VARIABLE ok : BOOLEAN := TRUE;
    BEGIN
      FOR i IN 0 TO 15 LOOP
        IF keep(15-i) = '1' THEN
          IF a(127-8*i DOWNTO 120-8*i) /= b(127-8*i DOWNTO 120-8*i) THEN
            ok := FALSE;
          END IF;
        END IF;
      END LOOP;
      RETURN ok;
    END;

    PROCEDURE chk_word(k : NATURAL;
                       d  : STD_LOGIC_VECTOR(127 DOWNTO 0);
                       kp : STD_LOGIC_VECTOR(15 DOWNTO 0);
                       us : STD_LOGIC_VECTOR(15 DOWNTO 0);
                       l  : STD_LOGIC) IS
    BEGIN
      IF exp_port /= k THEN
        IF NOT wrong_seen(k) THEN
          wrong_seen(k) := TRUE;
          fail("data on m_axis_" & INTEGER'IMAGE(k) & ", expected m_axis_" &
               INTEGER'IMAGE(exp_port));
        END IF;
      ELSIF di >= exp_n THEN
        fail("extra word #" & INTEGER'IMAGE(di) & " on m_axis_" & INTEGER'IMAGE(k));
      ELSE
        IF NOT data_ok(d, exp_words(di).data, exp_words(di).keep) THEN
          fail("m_axis_" & INTEGER'IMAGE(k) & " word " & INTEGER'IMAGE(di) &
               " TDATA exp " & hex128(exp_words(di).data) & " got " & hex128(d));
        END IF;
        IF kp /= exp_words(di).keep THEN
          fail("m_axis_" & INTEGER'IMAGE(k) & " word " & INTEGER'IMAGE(di) &
               " TKEEP exp " & hex16(exp_words(di).keep) & " got " & hex16(kp));
        END IF;
        IF us /= exp_words(di).user THEN
          fail("m_axis_" & INTEGER'IMAGE(k) & " word " & INTEGER'IMAGE(di) &
               " TUSER exp " & hex16(exp_words(di).user) & " got " & hex16(us));
        END IF;
        IF l /= exp_words(di).last THEN
          fail("m_axis_" & INTEGER'IMAGE(k) & " word " & INTEGER'IMAGE(di) &
               " TLAST exp " & STD_LOGIC'IMAGE(exp_words(di).last) &
               " got " & STD_LOGIC'IMAGE(l));
        END IF;
        di := di + 1;
      END IF;
    END;

  BEGIN
    WAIT UNTIL rising_edge(clk);
    IF rst_n = '0' THEN
      di := 0; ei := 0; last_seq := pkt_seq;
      wrong_seen := (FALSE, FALSE, FALSE, FALSE);
      mon_data_cnt <= 0; mon_event_cnt <= 0;
    ELSE
      IF pkt_seq /= last_seq THEN
        di := 0; ei := 0; last_seq := pkt_seq;
        wrong_seen := (FALSE, FALSE, FALSE, FALSE);
      END IF;

      IF m_axis_0_tvalid = '1' AND m_axis_0_tready = '1' THEN
        chk_word(0, m_axis_0_tdata, m_axis_0_tkeep, m_axis_0_tuser, m_axis_0_tlast);
      END IF;
      IF m_axis_1_tvalid = '1' AND m_axis_1_tready = '1' THEN
        chk_word(1, m_axis_1_tdata, m_axis_1_tkeep, m_axis_1_tuser, m_axis_1_tlast);
      END IF;
      IF m_axis_2_tvalid = '1' AND m_axis_2_tready = '1' THEN
        chk_word(2, m_axis_2_tdata, m_axis_2_tkeep, m_axis_2_tuser, m_axis_2_tlast);
      END IF;
      IF m_axis_3_tvalid = '1' AND m_axis_3_tready = '1' THEN
        chk_word(3, m_axis_3_tdata, m_axis_3_tkeep, m_axis_3_tuser, m_axis_3_tlast);
      END IF;

      IF m_axis_event_tvalid = '1' AND m_axis_event_tready = '1' THEN
        IF NOT exp_event_en THEN
          fail("unexpected event, tdata=" & hex32(m_axis_event_tdata));
        ELSIF ei = 0 THEN
          IF m_axis_event_tdata /= exp_event THEN
            fail("EVENT_TDATA exp " & hex32(exp_event) & " got " & hex32(m_axis_event_tdata));
          END IF;
          IF m_axis_event_tkeep /= "1111" THEN fail("EVENT_TKEEP != 0xF"); END IF;
          IF m_axis_event_tlast /= '1'    THEN fail("EVENT_TLAST != 1");   END IF;
        ELSE
          fail("second event per packet");
        END IF;
        ei := ei + 1;
      END IF;

      mon_data_cnt  <= di;
      mon_event_cnt <= ei;
    END IF;
    err_mon <= v_err;
  END PROCESS;

  ----------------------------------------------------------------------------
  -- PROTO: AXIS-стабильность и полный счётчик AXI4-Lite (IF-01, IF-03).
  ----------------------------------------------------------------------------
  p_proto : PROCESS
    TYPE t_snap IS RECORD
      v, r, l : STD_LOGIC;
      d : STD_LOGIC_VECTOR(127 DOWNTO 0);
      k : STD_LOGIC_VECTOR(15 DOWNTO 0);
      u : STD_LOGIC_VECTOR(15 DOWNTO 0);
    END RECORD;
    TYPE t_snap_arr IS ARRAY (0 TO 3) OF t_snap;
    VARIABLE ps : t_snap_arr;
    VARIABLE cur : t_snap;
    VARIABLE ev_v, ev_l : STD_LOGIC := '0';
    VARIABLE ev_d : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
    VARIABLE ev_k : STD_LOGIC_VECTOR(3 DOWNTO 0) := (OTHERS => '0');
    VARIABLE b_v, b_r : STD_LOGIC := '0';
    VARIABLE b_rs : STD_LOGIC_VECTOR(1 DOWNTO 0) := "00";
    VARIABLE r_v, r_r : STD_LOGIC := '0';
    VARIABLE r_rs : STD_LOGIC_VECTOR(1 DOWNTO 0) := "00";
    VARIABLE r_dt : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
    VARIABLE aw_v, aw_r : STD_LOGIC := '0';
    VARIABLE aw_a : STD_LOGIC_VECTOR(11 DOWNTO 0) := (OTHERS => '0');
    VARIABLE aw_p : STD_LOGIC_VECTOR(2 DOWNTO 0) := (OTHERS => '0');
    VARIABLE w_v, w_r : STD_LOGIC := '0';
    VARIABLE w_d : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
    VARIABLE w_s : STD_LOGIC_VECTOR(3 DOWNTO 0) := (OTHERS => '0');
    VARIABLE ar_v, ar_r : STD_LOGIC := '0';
    VARIABLE ar_a : STD_LOGIC_VECTOR(11 DOWNTO 0) := (OTHERS => '0');
    VARIABLE ar_p : STD_LOGIC_VECTOR(2 DOWNTO 0) := (OTHERS => '0');
    VARIABLE aw_cnt, w_cnt, b_cnt, ar_cnt, r_cnt : NATURAL := 0;
    VARIABLE v_err : NATURAL := 0;
    VARIABLE aw_hs, w_hs, b_hs, ar_hs, r_hs : BOOLEAN;
    VARIABLE pending_wr, pending_rd : NATURAL;

    PROCEDURE fail(msg : STRING) IS
    BEGIN
      v_err := v_err + 1;
      REPORT "FAIL @" & TIME'IMAGE(NOW) & " [proto] " & msg SEVERITY WARNING;
    END;

    PROCEDURE chk_stream(name : STRING; c, p : t_snap) IS
    BEGIN
      IF p.v = '1' AND p.r = '0' THEN
        IF c.v /= '1' THEN
          fail(name & ": VALID dropped before handshake");
        ELSIF c.d /= p.d OR c.k /= p.k OR c.u /= p.u OR c.l /= p.l THEN
          fail(name & ": payload changed before handshake");
        END IF;
      END IF;
      IF c.v = '1' AND (Is_X(c.d) OR Is_X(c.k) OR Is_X(c.u) OR Is_X(c.l)) THEN
        fail(name & ": X/Z on payload while VALID");
      END IF;
    END;

  BEGIN
    WAIT UNTIL rising_edge(clk);
    IF rst_n = '0' THEN
      FOR i IN 0 TO 3 LOOP ps(i).v := '0'; END LOOP;
      ev_v := '0'; b_v := '0'; r_v := '0';
      aw_v := '0'; w_v := '0'; ar_v := '0';
      aw_cnt := 0; w_cnt := 0; b_cnt := 0; ar_cnt := 0; r_cnt := 0;
      axi_aw_cnt <= 0; axi_w_cnt <= 0; axi_b_cnt <= 0;
      axi_ar_cnt <= 0; axi_r_cnt <= 0;
    ELSE
      -- AXIS: удержание VALID/полей и отсутствие X.
      cur := (v => m_axis_0_tvalid, r => m_axis_0_tready, l => m_axis_0_tlast,
              d => m_axis_0_tdata, k => m_axis_0_tkeep, u => m_axis_0_tuser);
      chk_stream("m_axis_0", cur, ps(0)); ps(0) := cur;
      cur := (v => m_axis_1_tvalid, r => m_axis_1_tready, l => m_axis_1_tlast,
              d => m_axis_1_tdata, k => m_axis_1_tkeep, u => m_axis_1_tuser);
      chk_stream("m_axis_1", cur, ps(1)); ps(1) := cur;
      cur := (v => m_axis_2_tvalid, r => m_axis_2_tready, l => m_axis_2_tlast,
              d => m_axis_2_tdata, k => m_axis_2_tkeep, u => m_axis_2_tuser);
      chk_stream("m_axis_2", cur, ps(2)); ps(2) := cur;
      cur := (v => m_axis_3_tvalid, r => m_axis_3_tready, l => m_axis_3_tlast,
              d => m_axis_3_tdata, k => m_axis_3_tkeep, u => m_axis_3_tuser);
      chk_stream("m_axis_3", cur, ps(3)); ps(3) := cur;

      IF ev_v = '1' AND m_axis_event_tready = '0' THEN
        IF m_axis_event_tvalid /= '1' THEN
          fail("event: VALID dropped before handshake");
        ELSIF m_axis_event_tdata /= ev_d OR m_axis_event_tkeep /= ev_k
           OR m_axis_event_tlast /= ev_l THEN
          fail("event: payload changed before handshake");
        END IF;
      END IF;
      IF m_axis_event_tvalid = '1' AND Is_X(m_axis_event_tdata) THEN
        fail("event: X on TDATA while VALID");
      END IF;
      ev_v := m_axis_event_tvalid; ev_d := m_axis_event_tdata;
      ev_k := m_axis_event_tkeep;  ev_l := m_axis_event_tlast;

      -- AW / W / AR: VALID и содержимое держатся до READY.
      IF aw_v = '1' AND aw_r = '0' THEN
        IF s_axi_awvalid /= '1' THEN
          fail("AXI: AWVALID dropped before AWREADY");
        ELSIF s_axi_awaddr /= aw_a OR s_axi_awprot /= aw_p THEN
          fail("AXI: AWADDR/AWPROT changed before AWREADY");
        END IF;
      END IF;
      IF w_v = '1' AND w_r = '0' THEN
        IF s_axi_wvalid /= '1' THEN
          fail("AXI: WVALID dropped before WREADY");
        ELSIF s_axi_wdata /= w_d OR s_axi_wstrb /= w_s THEN
          fail("AXI: WDATA/WSTRB changed before WREADY");
        END IF;
      END IF;
      IF ar_v = '1' AND ar_r = '0' THEN
        IF s_axi_arvalid /= '1' THEN
          fail("AXI: ARVALID dropped before ARREADY");
        ELSIF s_axi_araddr /= ar_a OR s_axi_arprot /= ar_p THEN
          fail("AXI: ARADDR/ARPROT changed before ARREADY");
        END IF;
      END IF;
      aw_v := s_axi_awvalid; aw_r := s_axi_awready;
      aw_a := s_axi_awaddr;  aw_p := s_axi_awprot;
      w_v := s_axi_wvalid;   w_r := s_axi_wready;
      w_d := s_axi_wdata;    w_s := s_axi_wstrb;
      ar_v := s_axi_arvalid; ar_r := s_axi_arready;
      ar_a := s_axi_araddr;  ar_p := s_axi_arprot;

      -- B: ровно один ответ на принятую пару AW+W.
      IF b_v = '1' AND b_r = '0' THEN
        IF s_axi_bvalid /= '1' THEN
          fail("AXI: BVALID dropped before BREADY");
        ELSIF s_axi_bresp /= b_rs THEN
          fail("AXI: BRESP changed before BREADY");
        END IF;
      END IF;
      IF s_axi_bvalid = '1' AND Is_X(s_axi_bresp) THEN fail("AXI: X on BRESP"); END IF;
      b_v := s_axi_bvalid; b_r := s_axi_bready; b_rs := s_axi_bresp;

      -- R: ровно один ответ на принятый AR.
      IF r_v = '1' AND r_r = '0' THEN
        IF s_axi_rvalid /= '1' THEN
          fail("AXI: RVALID dropped before RREADY");
        ELSIF s_axi_rresp /= r_rs OR s_axi_rdata /= r_dt THEN
          fail("AXI: RDATA/RRESP changed before RREADY");
        END IF;
      END IF;
      IF s_axi_rvalid = '1' AND (Is_X(s_axi_rresp) OR Is_X(s_axi_rdata)) THEN
        fail("AXI: X on RDATA/RRESP while VALID");
      END IF;
      r_v := s_axi_rvalid; r_r := s_axi_rready; r_rs := s_axi_rresp; r_dt := s_axi_rdata;

      -- Счётчики транзакций.
      aw_hs := (s_axi_awvalid = '1' AND s_axi_awready = '1');
      w_hs  := (s_axi_wvalid  = '1' AND s_axi_wready  = '1');
      b_hs  := (s_axi_bvalid  = '1' AND s_axi_bready  = '1');
      ar_hs := (s_axi_arvalid = '1' AND s_axi_arready = '1');
      r_hs  := (s_axi_rvalid  = '1' AND s_axi_rready  = '1');

      IF aw_cnt < w_cnt THEN pending_wr := aw_cnt; ELSE pending_wr := w_cnt; END IF;
      pending_wr := pending_wr - b_cnt;
      pending_rd := ar_cnt - r_cnt;

      IF s_axi_bvalid = '1' THEN
        IF pending_wr = 0 AND NOT (aw_hs AND w_hs) THEN
          fail("AXI: BVALID without accepted AW+W pair");
        END IF;
      END IF;
      IF b_hs THEN
        IF pending_wr = 0 AND NOT (aw_hs AND w_hs) THEN
          fail("AXI: extra B handshake");
        END IF;
        IF s_axi_bresp /= "00" THEN fail("AXI: BRESP != OKAY"); END IF;
        b_cnt := b_cnt + 1;
      END IF;

      IF s_axi_rvalid = '1' THEN
        IF pending_rd = 0 AND NOT ar_hs THEN
          fail("AXI: RVALID without accepted AR");
        END IF;
      END IF;
      IF r_hs THEN
        IF pending_rd = 0 AND NOT ar_hs THEN
          fail("AXI: extra R handshake");
        END IF;
        IF s_axi_rresp /= "00" THEN fail("AXI: RRESP != OKAY"); END IF;
        r_cnt := r_cnt + 1;
      END IF;

      IF aw_hs THEN aw_cnt := aw_cnt + 1; END IF;
      IF w_hs  THEN w_cnt  := w_cnt  + 1; END IF;
      IF ar_hs THEN ar_cnt := ar_cnt + 1; END IF;

      IF b_cnt > aw_cnt OR b_cnt > w_cnt THEN
        fail("AXI: more B responses than AW/W pairs");
      END IF;
      IF r_cnt > ar_cnt THEN
        fail("AXI: more R responses than AR requests");
      END IF;

      axi_aw_cnt <= aw_cnt; axi_w_cnt <= w_cnt; axi_b_cnt <= b_cnt;
      axi_ar_cnt <= ar_cnt; axi_r_cnt <= r_cnt;
    END IF;
    err_proto <= v_err;
  END PROCESS;

  ----------------------------------------------------------------------------
  -- IDLE: на невыбранных выходах TVALID=0; после пакета нет лишних VALID.
  ----------------------------------------------------------------------------
  p_idle : PROCESS
    TYPE t_bool4 IS ARRAY (0 TO 3) OF BOOLEAN;
    VARIABLE v_err : NATURAL := 0;
    VARIABLE prev_v : t_bool4 := (FALSE, FALSE, FALSE, FALSE);
    VARIABLE last_seq : NATURAL := 0;

    PROCEDURE fail(msg : STRING) IS
    BEGIN
      v_err := v_err + 1;
      REPORT "FAIL @" & TIME'IMAGE(NOW) & " [idle] " & msg SEVERITY WARNING;
    END;

    PROCEDURE chk_port(name : STRING; k : NATURAL; v : STD_LOGIC) IS
    BEGIN
      IF k /= exp_port THEN
        IF v = '1' THEN
          fail(name & ": TVALID=1 on unselected output");
        END IF;
      ELSIF mon_data_cnt >= exp_n THEN
        IF v = '1' THEN
          fail(name & ": extra TVALID after expected words");
        END IF;
      END IF;
    END;

  BEGIN
    WAIT UNTIL rising_edge(clk);
    IF rst_n = '1' THEN
      IF pkt_seq /= last_seq THEN
        prev_v := (FALSE, FALSE, FALSE, FALSE);
        last_seq := pkt_seq;
      END IF;
      IF m_axis_0_tvalid = '1' AND NOT prev_v(0) THEN
        chk_port("m_axis_0", 0, m_axis_0_tvalid);
      END IF;
      IF m_axis_1_tvalid = '1' AND NOT prev_v(1) THEN
        chk_port("m_axis_1", 1, m_axis_1_tvalid);
      END IF;
      IF m_axis_2_tvalid = '1' AND NOT prev_v(2) THEN
        chk_port("m_axis_2", 2, m_axis_2_tvalid);
      END IF;
      IF m_axis_3_tvalid = '1' AND NOT prev_v(3) THEN
        chk_port("m_axis_3", 3, m_axis_3_tvalid);
      END IF;
      IF ((NOT exp_event_en) OR (mon_event_cnt >= 1)) AND
         m_axis_event_tvalid = '1' THEN
        fail("m_axis_event: TVALID=1 when no event expected");
      END IF;
      prev_v := (m_axis_0_tvalid = '1', m_axis_1_tvalid = '1',
                 m_axis_2_tvalid = '1', m_axis_3_tvalid = '1');
    ELSE
      prev_v := (FALSE, FALSE, FALSE, FALSE);
      last_seq := pkt_seq;
    END IF;
    err_idle <= v_err;
  END PROCESS;

  ----------------------------------------------------------------------------
  -- SEQUENCER: драйверы, теневые регистры, эталонная модель, тесты.
  ----------------------------------------------------------------------------
  p_stim : PROCESS
    TYPE t_bool32 IS ARRAY (1 TO C_LAST_TEST) OF BOOLEAN;

    VARIABLE seed1 : POSITIVE := 44444;
    VARIABLE seed2 : POSITIVE := 55555;
    VARIABLE r     : REAL;
    VARIABLE v_err : NATURAL := 0;
    VARIABLE abort_test : BOOLEAN := FALSE;
    VARIABLE axi_ok : BOOLEAN := TRUE;
    VARIABLE test_failed : BOOLEAN := FALSE;
    VARIABLE d     : STD_LOGIC_VECTOR(31 DOWNTO 0);
    VARIABLE sh_regs : t_regfile(0 TO 35) := (OTHERS => (OTHERS => '0'));
    VARIABLE ac_regs : t_regfile(0 TO 35) := (OTHERS => (OTHERS => '0'));
    VARIABLE def_shadow : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
    VARIABLE def_active : STD_LOGIC_VECTOR(31 DOWNTO 0) := (OTHERS => '0');
    VARIABLE hit_exp : t_nat4 := (0, 0, 0, 0);
    VARIABLE pkt : t_words(0 TO C_MAX_WORDS-1);
    VARIABLE pn  : NATURAL := 0;
    VARIABLE sd : STD_LOGIC_VECTOR(127 DOWNTO 0);
    VARIABLE sk : STD_LOGIC_VECTOR(15 DOWNTO 0);
    VARIABLE su : STD_LOGIC_VECTOR(15 DOWNTO 0);
    VARIABLE sl : STD_LOGIC;
    VARIABLE cyc : NATURAL := 0;
    VARIABLE raw_aw_done, raw_w_done, raw_b_seen, raw_r_seen : BOOLEAN := FALSE;
    VARIABLE pass_cnt : NATURAL := 0;
    VARIABLE fail_cnt : NATURAL := 0;
    VARIABLE big128 : t_bytes(0 TO 2047);
    VARIABLE big130 : t_bytes(0 TO 2079);
    VARIABLE test_pass : t_bool32 := (OTHERS => FALSE);
    VARIABLE test_done : t_bool32 := (OTHERS => FALSE);
    VARIABLE base_seq, base_mon, base_proto, base_idle : NATURAL := 0;

    PROCEDURE fail(msg : STRING) IS
    BEGIN
      v_err := v_err + 1;
      test_failed := TRUE;
      REPORT "FAIL @" & TIME'IMAGE(NOW) & " [seq] " & msg SEVERITY WARNING;
    END;

    PROCEDURE check(cond : BOOLEAN; msg : STRING) IS
    BEGIN
      IF NOT cond THEN fail(msg); END IF;
    END;

    ---------------- полный сброс DUT и эталонной модели ----------------------
    PROCEDURE do_reset IS
    BEGIN
      s_axi_awvalid <= '0'; s_axi_wvalid <= '0'; s_axi_bready <= '0';
      s_axi_arvalid <= '0'; s_axi_rready <= '0'; s_axis_tvalid <= '0';
      s_axi_awprot <= "000"; s_axi_arprot <= "000";
      s_axis_tdata <= (OTHERS => '0'); s_axis_tkeep <= (OTHERS => '0');
      s_axis_tuser <= (OTHERS => '0'); s_axis_tlast <= '0';
      bp_hold <= (OTHERS => '0');
      bp_rand <= (OTHERS => '0');
      man_en <= (OTHERS => '0');
      man_rdy <= (OTHERS => '0');
      exp_port <= C_NO_PORT; exp_n <= 0;
      exp_event_en <= FALSE; exp_event <= (OTHERS => '0');
      rst_n <= '0';
      FOR i IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
      WAIT UNTIL falling_edge(clk);
      rst_n <= '1';
      WAIT UNTIL rising_edge(clk);
      WAIT UNTIL rising_edge(clk);
      sh_regs := (OTHERS => (OTHERS => '0'));
      ac_regs := (OTHERS => (OTHERS => '0'));
      def_shadow := (OTHERS => '0');
      def_active := (OTHERS => '0');
      hit_exp := (0, 0, 0, 0);
    END;

    ---------------- журнал теста ---------------------------------------------
    PROCEDURE begin_test(id : NATURAL; name : STRING) IS
    BEGIN
      test_id <= id;
      REPORT "------------------------------------------------------------";
      REPORT "START " & tid(id) & ": " & name;
      test_failed := FALSE;
      abort_test := FALSE;
      do_reset;
      base_seq := v_err;
      base_mon := err_mon;
      base_proto := err_proto;
      base_idle := err_idle;
    END;

    PROCEDURE end_test(id : NATURAL) IS
      VARIABLE pass : BOOLEAN;
      VARIABLE dm, dp, di : NATURAL;
    BEGIN
      FOR i IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
      dm := err_mon - base_mon;
      dp := err_proto - base_proto;
      di := err_idle - base_idle;
      pass := (NOT test_failed) AND (v_err = base_seq) AND
              (dm = 0) AND (dp = 0) AND (di = 0);
      IF pass THEN
        REPORT "PASS " & tid(id);
        test_pass(id) := TRUE;
      ELSE
        REPORT "FAIL " & tid(id) & " (seq=" & INTEGER'IMAGE(v_err - base_seq) &
               ", mon=" & INTEGER'IMAGE(dm) & ", proto=" & INTEGER'IMAGE(dp) &
               ", idle=" & INTEGER'IMAGE(di) & ")";
        test_pass(id) := FALSE;
      END IF;
      test_done(id) := TRUE;
    END;

    ---------------- AXI4-Lite: запись ----------------------------------------
    -- AW и W независимы; задержки задаются в тактах. BREADY выставляется
    -- только после BVALID (+b_delay тактов), проверяется удержание ответа.
    PROCEDURE axi_wr(addr : STD_LOGIC_VECTOR(11 DOWNTO 0);
                     data : STD_LOGIC_VECTOR(31 DOWNTO 0);
                     strb : STD_LOGIC_VECTOR(3 DOWNTO 0);
                     aw_delay : NATURAL := 0;
                     w_delay  : NATURAL := 0;
                     b_delay  : NATURAL := 0;
                     awprot   : STD_LOGIC_VECTOR(2 DOWNTO 0) := "000") IS
      VARIABLE aw_started, w_started : BOOLEAN := FALSE;
      VARIABLE aw_done, w_done, b_seen, b_done : BOOLEAN := FALSE;
      VARIABLE b_wait, cyc : NATURAL := 0;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      axi_ok := TRUE;
      WAIT UNTIL falling_edge(clk);
      s_axi_bready <= '0';
      LOOP
        IF (NOT aw_started) AND (NOT aw_done) AND (cyc >= aw_delay) THEN
          s_axi_awaddr <= addr; s_axi_awprot <= awprot;
          s_axi_awvalid <= '1'; aw_started := TRUE;
        END IF;
        IF (NOT w_started) AND (NOT w_done) AND (cyc >= w_delay) THEN
          s_axi_wdata <= data; s_axi_wstrb <= strb;
          s_axi_wvalid <= '1'; w_started := TRUE;
        END IF;
        IF aw_done THEN s_axi_awvalid <= '0'; END IF;
        IF w_done  THEN s_axi_wvalid  <= '0'; END IF;

        IF b_done THEN
          s_axi_bready <= '0';
        ELSIF b_seen THEN
          IF b_wait >= b_delay THEN
            s_axi_bready <= '1';
          ELSE
            s_axi_bready <= '0';
            b_wait := b_wait + 1;
          END IF;
        ELSE
          s_axi_bready <= '0';
        END IF;

        WAIT UNTIL rising_edge(clk);
        IF aw_started AND s_axi_awvalid = '1' AND s_axi_awready = '1' THEN
          aw_done := TRUE;
        END IF;
        IF w_started AND s_axi_wvalid = '1' AND s_axi_wready = '1' THEN
          w_done := TRUE;
        END IF;
        IF (NOT b_seen) AND s_axi_bvalid = '1' THEN
          b_seen := TRUE; b_wait := 0;
        END IF;
        IF s_axi_bvalid = '1' AND s_axi_bready = '1' THEN
          b_done := TRUE;
        END IF;
        EXIT WHEN aw_done AND w_done AND b_done;

        cyc := cyc + 1;
        IF cyc > C_TIMEOUT THEN
          axi_ok := FALSE; abort_test := TRUE;
          fail("AXI WR timeout, addr=0x" & hex32(X"00000" & addr));
          do_reset;
          RETURN;
        END IF;
        WAIT UNTIL falling_edge(clk);
      END LOOP;
      WAIT UNTIL falling_edge(clk);
      s_axi_bready <= '0';
      IF s_axi_bresp /= "00" THEN fail("AXI WR: BRESP != OKAY"); END IF;
    END;

    ---------------- AXI4-Lite: чтение (раздельно AR и R) --------------------
    PROCEDURE axi_rd_start(addr : STD_LOGIC_VECTOR(11 DOWNTO 0);
                           arprot : STD_LOGIC_VECTOR(2 DOWNTO 0) := "000") IS
      VARIABLE cyc : NATURAL := 0;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      axi_ok := TRUE;
      WAIT UNTIL falling_edge(clk);
      s_axi_araddr <= addr; s_axi_arprot <= arprot;
      s_axi_arvalid <= '1'; s_axi_rready <= '0';
      LOOP
        WAIT UNTIL rising_edge(clk);
        EXIT WHEN s_axi_arvalid = '1' AND s_axi_arready = '1';
        cyc := cyc + 1;
        IF cyc > C_TIMEOUT THEN
          axi_ok := FALSE; abort_test := TRUE;
          fail("AXI RD: no ARREADY, addr=0x" & hex32(X"00000" & addr));
          do_reset;
          RETURN;
        END IF;
        WAIT UNTIL falling_edge(clk);
      END LOOP;
      WAIT UNTIL falling_edge(clk);
      s_axi_arvalid <= '0';
    END;

    PROCEDURE axi_rd_wait(VARIABLE data : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
                          r_delay : NATURAL := 0) IS
      VARIABLE r_seen, r_done : BOOLEAN := FALSE;
      VARIABLE r_wait, cyc : NATURAL := 0;
    BEGIN
      data := (OTHERS => '0');
      IF abort_test THEN RETURN; END IF;
      WAIT UNTIL falling_edge(clk);
      s_axi_rready <= '0';
      LOOP
        IF r_done THEN
          s_axi_rready <= '0';
        ELSIF r_seen THEN
          IF r_wait >= r_delay THEN
            s_axi_rready <= '1';
          ELSE
            s_axi_rready <= '0';
            r_wait := r_wait + 1;
          END IF;
        ELSE
          s_axi_rready <= '0';
        END IF;

        WAIT UNTIL rising_edge(clk);
        IF (NOT r_seen) AND s_axi_rvalid = '1' THEN
          r_seen := TRUE; r_wait := 0;
        END IF;
        IF s_axi_rvalid = '1' AND s_axi_rready = '1' THEN
          data := s_axi_rdata; r_done := TRUE;
        END IF;
        EXIT WHEN r_done;

        cyc := cyc + 1;
        IF cyc > C_TIMEOUT THEN
          abort_test := TRUE;
          fail("AXI RD: no RVALID");
          do_reset;
          RETURN;
        END IF;
        WAIT UNTIL falling_edge(clk);
      END LOOP;
      WAIT UNTIL falling_edge(clk);
      s_axi_rready <= '0';
      IF s_axi_rresp /= "00" THEN fail("AXI RD: RRESP != OKAY"); END IF;
    END;

    PROCEDURE axi_rd(addr : STD_LOGIC_VECTOR(11 DOWNTO 0);
                     VARIABLE data : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
                     r_delay : NATURAL := 0;
                     arprot  : STD_LOGIC_VECTOR(2 DOWNTO 0) := "000") IS
    BEGIN
      IF abort_test THEN data := (OTHERS => '0'); RETURN; END IF;
      axi_rd_start(addr, arprot);
      IF abort_test THEN data := (OTHERS => '0'); RETURN; END IF;
      axi_rd_wait(data, r_delay);
    END;

    ---------------- теневая модель регистров (PC-04, PC-05) ------------------
    FUNCTION merge(kept, wr : STD_LOGIC_VECTOR(31 DOWNTO 0);
                   strb : STD_LOGIC_VECTOR(3 DOWNTO 0))
      RETURN STD_LOGIC_VECTOR IS
      VARIABLE res : STD_LOGIC_VECTOR(31 DOWNTO 0) := kept;
    BEGIN
      FOR b IN 0 TO 3 LOOP
        IF strb(b) = '1' THEN res(8*b+7 DOWNTO 8*b) := wr(8*b+7 DOWNTO 8*b); END IF;
      END LOOP;
      RETURN res;
    END;

    FUNCTION reg_idx(a : NATURAL) RETURN NATURAL IS
    BEGIN
      IF a < 16#100# THEN RETURN a/4; END IF;
      RETURN 4 + (a - 16#100#)/4;
    END;

    PROCEDURE reg_write(addr : STD_LOGIC_VECTOR(11 DOWNTO 0);
                        data : STD_LOGIC_VECTOR(31 DOWNTO 0);
                        strb : STD_LOGIC_VECTOR(3 DOWNTO 0)) IS
      VARIABLE a : NATURAL;
    BEGIN
      axi_wr(addr, data, strb);
      IF abort_test THEN RETURN; END IF;
      a := to_integer(unsigned(addr));
      IF a = 16#000# THEN
        IF strb(0) = '1' THEN
          IF data(1) = '1' THEN ac_regs := sh_regs; END IF;       -- COMMIT
          IF data(2) = '1' THEN hit_exp := (0, 0, 0, 0); END IF;  -- CLEAR
        END IF;
      ELSIF a = 16#008# THEN
        def_shadow := merge(def_shadow, data, strb);               -- DEFAULT_ACTION
      ELSIF a >= 16#100# AND a < 16#180# THEN
        -- Невыровненные адреса и зарезервированные B+0x14/0x18/0x1C
        -- игнорируются (IF-04).
        IF (a MOD 4) = 0 AND
           ((a - 16#100#) MOD 16#20#) /= 16#14# AND
           ((a - 16#100#) MOD 16#20#) /= 16#18# AND
           ((a - 16#100#) MOD 16#20#) /= 16#1C# THEN
          sh_regs(reg_idx(a)) := merge(sh_regs(reg_idx(a)), data, strb);
        END IF;
      END IF;
    END;

    PROCEDURE set_rule(N : NATURAL;
                       eth_v, eth_m : STD_LOGIC_VECTOR(15 DOWNTO 0);
                       prt_v, prt_m : STD_LOGIC_VECTOR(7 DOWNTO 0);
                       dst_v, dst_m : STD_LOGIC_VECTOR(15 DOWNTO 0);
                       act : STD_LOGIC_VECTOR(31 DOWNTO 0)) IS
      VARIABLE b : STD_LOGIC_VECTOR(11 DOWNTO 0);
    BEGIN
      IF abort_test THEN RETURN; END IF;
      b := STD_LOGIC_VECTOR(to_unsigned(16#100# + N*16#20#, 12));
      reg_write(b, X"0000" & eth_v, "1111");
      reg_write(STD_LOGIC_VECTOR(unsigned(b)+4), X"0000" & eth_m, "1111");
      reg_write(STD_LOGIC_VECTOR(unsigned(b)+8), X"0000" & prt_m & prt_v, "1111");
      reg_write(STD_LOGIC_VECTOR(unsigned(b)+12), dst_m & dst_v, "1111");
      reg_write(STD_LOGIC_VECTOR(unsigned(b)+16), act, "1111");
    END;

    PROCEDURE commit_enable IS
    BEGIN
      reg_write(X"000", X"00000003", "1111");
    END;

    ---------------- эталонный парсер заголовка (PC-01, PC-02) ----------------
    PROCEDURE get_byte(p : NATURAL; ws : t_words; n : NATURAL;
                       VARIABLE d : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
                       VARIABLE ok : OUT BOOLEAN) IS
      VARIABLE w, b : NATURAL;
    BEGIN
      w := p/16; b := p MOD 16;
      IF w >= n OR ws(w).keep(15-b) /= '1' THEN
        ok := FALSE; d := X"00";
      ELSE
        ok := TRUE; d := ws(w).data(127-8*b DOWNTO 120-8*b);
      END IF;
    END;

    FUNCTION parse_hdr(ws : t_words; n : NATURAL) RETURN t_hdr IS
      VARIABLE h : t_hdr := (valid => TRUE, et => X"0000",
                             proto => X"00", dport => X"0000");
      VARIABLE pos, tags, O, ihl, hlen, l4 : NATURAL := 0;
      VARIABLE b1, b2 : STD_LOGIC_VECTOR(7 DOWNTO 0);
      VARIABLE ok1, ok2 : BOOLEAN;
    BEGIN
      -- Обязательные байты Ethernet II (DA/SA/EtherType).
      FOR i IN 0 TO 13 LOOP
        get_byte(i, ws, n, b1, ok1);
        IF NOT ok1 THEN h.valid := FALSE; RETURN h; END IF;
      END LOOP;

      pos := 12; tags := 0;
      LOOP
        get_byte(pos, ws, n, b1, ok1);
        get_byte(pos+1, ws, n, b2, ok2);
        IF NOT (ok1 AND ok2) THEN h.valid := FALSE; RETURN h; END IF;
        h.et := b1 & b2;
        IF tags < 2 AND (h.et = X"8100" OR h.et = X"88A8") THEN
          FOR j IN 0 TO 3 LOOP
            get_byte(pos+j, ws, n, b1, ok1);
            IF NOT ok1 THEN h.valid := FALSE; RETURN h; END IF;
          END LOOP;
          pos := pos + 4; tags := tags + 1;
        ELSE
          EXIT;
        END IF;
      END LOOP;
      O := pos + 2;

      IF h.et = X"0800" THEN
        get_byte(O, ws, n, b1, ok1);
        IF NOT ok1 OR b1(7 DOWNTO 4) /= "0100" THEN
          h.valid := FALSE; RETURN h;
        END IF;
        ihl := to_integer(unsigned(b1(3 DOWNTO 0)));
        IF ihl < 5 THEN h.valid := FALSE; RETURN h; END IF;
        hlen := 4*ihl;
        FOR i IN 0 TO hlen-1 LOOP
          get_byte(O+i, ws, n, b1, ok1);
          IF NOT ok1 THEN h.valid := FALSE; RETURN h; END IF;
        END LOOP;
        get_byte(O+9, ws, n, h.proto, ok1);
        IF NOT ok1 THEN h.valid := FALSE; RETURN h; END IF;
        l4 := O + hlen;
      ELSIF h.et = X"86DD" THEN
        FOR i IN 0 TO 39 LOOP
          get_byte(O+i, ws, n, b1, ok1);
          IF NOT ok1 THEN h.valid := FALSE; RETURN h; END IF;
        END LOOP;
        get_byte(O, ws, n, b1, ok1);
        IF b1(7 DOWNTO 4) /= "0110" THEN h.valid := FALSE; RETURN h; END IF;
        get_byte(O+6, ws, n, h.proto, ok1);
        IF NOT ok1 THEN h.valid := FALSE; RETURN h; END IF;
        l4 := O + 40;
      ELSE
        RETURN h;                                   -- не IP: protocol=0, port=0
      END IF;

      IF h.proto = X"06" OR h.proto = X"11" THEN
        get_byte(l4+2, ws, n, b1, ok1);
        get_byte(l4+3, ws, n, b2, ok2);
        IF NOT (ok1 AND ok2) THEN h.valid := FALSE; RETURN h; END IF;
        h.dport := b1 & b2;
      END IF;
      RETURN h;
    END;

    IMPURE FUNCTION rule_from(N : NATURAL) RETURN t_rule IS
      VARIABLE b : NATURAL := 4 + N*8;
      VARIABLE rr : t_rule;
    BEGIN
      rr.eth_v := ac_regs(b+0)(15 DOWNTO 0);
      rr.eth_m := ac_regs(b+1)(15 DOWNTO 0);
      rr.prt_v := ac_regs(b+2)(7 DOWNTO 0);
      rr.prt_m := ac_regs(b+2)(15 DOWNTO 8);
      rr.dst_v := ac_regs(b+3)(15 DOWNTO 0);
      rr.dst_m := ac_regs(b+3)(31 DOWNTO 16);
      rr.route := ac_regs(b+4)(1 DOWNTO 0);
      rr.drop  := ac_regs(b+4)(2);
      rr.cls   := ac_regs(b+4)(15 DOWNTO 8);
      rr.en    := ac_regs(b+4)(31);
      RETURN rr;
    END;

    FUNCTION rule_ok(rr : t_rule; h : t_hdr) RETURN BOOLEAN IS
    BEGIN
      IF rr.en /= '1' THEN RETURN FALSE; END IF;
      IF (h.et    AND rr.eth_m) /= (rr.eth_v AND rr.eth_m) THEN RETURN FALSE; END IF;
      IF (h.proto AND rr.prt_m) /= (rr.prt_v AND rr.prt_m) THEN RETURN FALSE; END IF;
      IF (h.dport AND rr.dst_m) /= (rr.dst_v AND rr.dst_m) THEN RETURN FALSE; END IF;
      RETURN TRUE;
    END;

    ---------------- сборка пакета из байтов (раскладка IF-02) ----------------
    PROCEDURE mk_words(bytes : t_bytes; nbytes : NATURAL;
                       usr : STD_LOGIC_VECTOR(15 DOWNTO 0);
                       vary : BOOLEAN;
                       VARIABLE res : OUT t_words(0 TO C_MAX_WORDS-1);
                       VARIABLE n   : OUT NATURAL) IS
      VARIABLE nw, bi : NATURAL;
    BEGIN
      nw := (nbytes + 15)/16;
      FOR w IN 0 TO C_MAX_WORDS-1 LOOP
        res(w) := C_WORD_IDLE;
      END LOOP;
      FOR w IN 0 TO nw-1 LOOP
        IF vary THEN
          res(w).user := STD_LOGIC_VECTOR(to_unsigned(w MOD 256, 8)) & usr(7 DOWNTO 0);
        ELSE
          res(w).user := usr;
        END IF;
        FOR b IN 0 TO 15 LOOP
          bi := w*16 + b;
          IF bi < nbytes THEN
            res(w).data(127-8*b DOWNTO 120-8*b) := bytes(bi);
            res(w).keep(15-b) := '1';
          END IF;
        END LOOP;
        IF w = nw-1 THEN res(w).last := '1'; END IF;
      END LOOP;
      n := nw;
    END;

    ---------------- драйвер s_axis -------------------------------------------
    -- mode 0: без пауз; 1: g1 после первого слова и g2 после второго;
    -- mode 2: случайные паузы 1..3 такта с вероятностью 0.25.
    PROCEDURE axis_send_range(ws : t_words; n : NATURAL; first : NATURAL;
                              g1, g2, mode : NATURAL) IS
      VARIABLE gap, cyc : NATURAL;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      FOR i IN first TO n-1 LOOP
        IF i > first THEN
          gap := 0;
          IF mode = 1 THEN
            IF i = first+1 THEN gap := g1;
            ELSIF i = first+2 THEN gap := g2; END IF;
          ELSIF mode = 2 THEN
            uniform(seed1, seed2, r);
            IF r < 0.25 THEN
              uniform(seed1, seed2, r);
              gap := 1 + INTEGER(r*3.0);
            END IF;
          END IF;
          IF gap > 0 THEN
            WAIT UNTIL falling_edge(clk);
            s_axis_tvalid <= '0';
            FOR g IN 1 TO gap LOOP WAIT UNTIL rising_edge(clk); END LOOP;
          END IF;
        END IF;

        WAIT UNTIL falling_edge(clk);
        s_axis_tdata <= ws(i).data; s_axis_tkeep <= ws(i).keep;
        s_axis_tuser <= ws(i).user; s_axis_tlast <= ws(i).last;
        s_axis_tvalid <= '1';
        cyc := 0;
        LOOP
          WAIT UNTIL rising_edge(clk);
          EXIT WHEN s_axis_tready = '1';
          cyc := cyc + 1;
          IF cyc > C_TIMEOUT THEN
            abort_test := TRUE;
            fail("AXIS: word #" & INTEGER'IMAGE(i) & " not accepted (timeout)");
            do_reset;
            RETURN;
          END IF;
        END LOOP;
      END LOOP;
      WAIT UNTIL falling_edge(clk);
      s_axis_tvalid <= '0';
    END;

    PROCEDURE axis_send(ws : t_words; n : NATURAL) IS
    BEGIN
      axis_send_range(ws, n, 0, 0, 0, 0);
    END;

    PROCEDURE axis_send_gaps(ws : t_words; n, g1, g2 : NATURAL) IS
    BEGIN
      axis_send_range(ws, n, 0, g1, g2, 1);
    END;

    PROCEDURE axis_send_rand(ws : t_words; n : NATURAL) IS
    BEGIN
      axis_send_range(ws, n, 0, 0, 0, 2);
    END;

    PROCEDURE axis_send_from(ws : t_words; n, first : NATURAL) IS
    BEGIN
      axis_send_range(ws, n, first, 0, 0, 0);
    END;

    -- Передать одно слово и снять TVALID сразу после handshake.
    PROCEDURE axis_send_word(w : t_axis_word) IS
      VARIABLE cyc : NATURAL := 0;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      WAIT UNTIL falling_edge(clk);
      s_axis_tdata <= w.data; s_axis_tkeep <= w.keep;
      s_axis_tuser <= w.user; s_axis_tlast <= w.last;
      s_axis_tvalid <= '1';
      LOOP
        WAIT UNTIL rising_edge(clk);
        EXIT WHEN s_axis_tready = '1';
        cyc := cyc + 1;
        IF cyc > C_TIMEOUT THEN
          abort_test := TRUE;
          fail("AXIS: single word not accepted (timeout)");
          do_reset;
          RETURN;
        END IF;
      END LOOP;
      WAIT UNTIL falling_edge(clk);
      s_axis_tvalid <= '0';
    END;

    ---------------- эталон + отправка пакета ---------------------------------
    PROCEDURE prepare_packet(VARIABLE ws : IN t_words(0 TO C_MAX_WORDS-1);
                             n : NATURAL) IS
      VARIABLE h   : t_hdr;
      VARIABLE rr  : t_rule;
      VARIABLE idx : NATURAL := 4;
      VARIABLE ovf, inv : BOOLEAN := FALSE;
      VARIABLE ev  : STD_LOGIC_VECTOR(31 DOWNTO 0);
      VARIABLE cls : STD_LOGIC_VECTOR(7 DOWNTO 0);
      VARIABLE rte : STD_LOGIC_VECTOR(1 DOWNTO 0);
      VARIABLE drp : STD_LOGIC;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      h := parse_hdr(ws, n);
      inv := NOT h.valid;
      IF n >= 128 THEN ovf := (ws(127).last = '0'); END IF;
      def_active := def_shadow;                 -- PC-04: фиксация на пакете

      pkt_seq <= pkt_seq + 1;
      exp_event_en <= FALSE;
      exp_port <= C_NO_PORT;
      exp_n <= 0;

      IF inv OR ovf THEN
        cls := def_active(15 DOWNTO 8);
        rte := def_active(1 DOWNTO 0);
        ev := (OTHERS => '0');
        ev(7 DOWNTO 0) := cls; ev(9 DOWNTO 8) := rte;
        ev(15 DOWNTO 12) := "0100";
        IF ovf THEN ev(30) := '1'; END IF;
        IF inv THEN ev(31) := '1'; END IF;
        exp_event <= ev; exp_event_en <= TRUE;
      ELSE
        FOR i IN 0 TO 3 LOOP
          rr := rule_from(i);
          IF idx = 4 AND rule_ok(rr, h) THEN idx := i; END IF;
        END LOOP;
        IF idx < 4 THEN
          rr  := rule_from(idx);
          cls := rr.cls; rte := rr.route; drp := rr.drop;
          hit_exp(idx) := hit_exp(idx) + 1;
        ELSE
          cls := def_active(15 DOWNTO 8);
          rte := def_active(1 DOWNTO 0);
          drp := def_active(2);
        END IF;

        IF drp = '1' THEN
          ev := (OTHERS => '0');
          ev(7 DOWNTO 0) := cls; ev(9 DOWNTO 8) := rte;
          IF idx < 4 THEN
            ev(15 DOWNTO 12) := STD_LOGIC_VECTOR(to_unsigned(idx, 4));
          ELSE
            ev(15 DOWNTO 12) := "0100";
          END IF;
          exp_event <= ev; exp_event_en <= TRUE;
        ELSE
          exp_port <= to_integer(unsigned(rte));
          exp_n <= n;
          FOR i IN 0 TO n-1 LOOP
            exp_words(i) <= (data => ws(i).data, keep => ws(i).keep,
                             user => ws(i).user(15 DOWNTO 8) & cls,
                             last => ws(i).last);
          END LOOP;
        END IF;
      END IF;
    END;

    PROCEDURE run_packet(VARIABLE ws : IN t_words(0 TO C_MAX_WORDS-1);
                         n : NATURAL;
                         mode : NATURAL := 0;
                         g1 : NATURAL := 0;
                         g2 : NATURAL := 0) IS
    BEGIN
      prepare_packet(ws, n);
      axis_send_range(ws, n, 0, g1, g2, mode);
    END;

    PROCEDURE wait_service IS
      VARIABLE ok : BOOLEAN;
      VARIABLE cyc, quiet : NATURAL := 0;
      VARIABLE anyv : BOOLEAN;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      -- Пакет считается обработанным, когда эталонные приёмники получили всё
      -- ожидаемое либо когда все выходы и событие долго молчат. Второе условие
      -- не даёт зависнуть на потерянном слове (DUT без удержания TREADY).
      LOOP
        WAIT UNTIL rising_edge(clk);
        ok := ((exp_port = C_NO_PORT) OR (mon_data_cnt >= exp_n)) AND
              ((NOT exp_event_en) OR (mon_event_cnt >= 1));
        EXIT WHEN ok;

        anyv := (m_axis_0_tvalid = '1') OR (m_axis_1_tvalid = '1') OR
                (m_axis_2_tvalid = '1') OR (m_axis_3_tvalid = '1') OR
                (m_axis_event_tvalid = '1');
        IF anyv THEN quiet := 0; ELSE quiet := quiet + 1; END IF;
        EXIT WHEN quiet >= 80;

        cyc := cyc + 1;
        IF cyc > 20000 THEN
          fail("packet not serviced (timeout)");
          abort_test := TRUE;
          do_reset;
          RETURN;
        END IF;
      END LOOP;

      IF exp_port /= C_NO_PORT AND mon_data_cnt < exp_n THEN
        fail("missed " & INTEGER'IMAGE(exp_n - mon_data_cnt) & " of " &
             INTEGER'IMAGE(exp_n) & " words on m_axis_" &
             INTEGER'IMAGE(exp_port));
      END IF;
      IF exp_event_en AND mon_event_cnt = 0 THEN
        fail("event not delivered");
      END IF;
      FOR i IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
    END;

    PROCEDURE check_status(eb, eo : STD_LOGIC; tag : STRING) IS
      VARIABLE dd : STD_LOGIC_VECTOR(31 DOWNTO 0);
    BEGIN
      IF abort_test THEN RETURN; END IF;
      axi_rd(X"004", dd);
      IF abort_test THEN RETURN; END IF;
      check(dd(0) = eb, tag & ": BUSY exp " & STD_LOGIC'IMAGE(eb) &
                          " got " & STD_LOGIC'IMAGE(dd(0)));
      check(dd(1) = eo, tag & ": OVERFLOW exp " & STD_LOGIC'IMAGE(eo) &
                          " got " & STD_LOGIC'IMAGE(dd(1)));
      check(dd(31 DOWNTO 2) = "000000000000000000000000000000",
            tag & ": STATUS reserved bits != 0");
    END;

    PROCEDURE check_counters(tag : STRING) IS
      VARIABLE dd : STD_LOGIC_VECTOR(31 DOWNTO 0);
      VARIABLE aa : STD_LOGIC_VECTOR(11 DOWNTO 0);
    BEGIN
      IF abort_test THEN RETURN; END IF;
      FOR i IN 0 TO 3 LOOP
        aa := STD_LOGIC_VECTOR(to_unsigned(16#114# + i*16#20#, 12));
        axi_rd(aa, dd);
        IF abort_test THEN RETURN; END IF;
        check(dd = STD_LOGIC_VECTOR(to_unsigned(hit_exp(i), 32)),
              tag & ": HIT_COUNTER(" & INTEGER'IMAGE(i) & ") exp " &
              INTEGER'IMAGE(hit_exp(i)) & " got " &
              INTEGER'IMAGE(to_integer(unsigned(dd))));
      END LOOP;
    END;

    ---------------- ручное управление READY / ожидание VALID ---------------
    PROCEDURE force_ready(p : NATURAL; v : STD_LOGIC) IS
    BEGIN
      man_en(p) <= '1';
      man_rdy(p) <= v;
    END;

    PROCEDURE release_ready(p : NATURAL) IS
    BEGIN
      man_en(p) <= '0';
    END;

    PROCEDURE set_hold(p : NATURAL) IS
    BEGIN
      bp_hold(p) <= '1';
    END;

    PROCEDURE clear_hold(p : NATURAL) IS
    BEGIN
      bp_hold(p) <= '0';
    END;

    -- Проверка, что DUT не начал выдачу до TLAST (PC-01: пакет принимается
    -- целиком, затем направляется).
    PROCEDURE check_no_output(cycles : NATURAL; tag : STRING) IS
      VARIABLE bad : BOOLEAN := FALSE;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      FOR c IN 1 TO cycles LOOP
        WAIT UNTIL rising_edge(clk);
        IF m_axis_0_tvalid = '1' OR m_axis_1_tvalid = '1' OR
           m_axis_2_tvalid = '1' OR m_axis_3_tvalid = '1' OR
           m_axis_event_tvalid = '1' THEN
          bad := TRUE;
        END IF;
      END LOOP;
      check(NOT bad, tag & ": output asserted before TLAST");
    END;

    -- Проверка, что новый пакет не принимается, пока DUT занят (BUSY=1).
    -- Передаётся полноценное однословное слово с TLAST, чтобы при ошибке
    -- DUT не завис в ожидании продолжения пакета.
    PROCEDURE check_input_blocked(cycles : NATURAL;
                                  w : t_axis_word;
                                  tag : STRING) IS
      VARIABLE bad : BOOLEAN := FALSE;
    BEGIN
      IF abort_test THEN RETURN; END IF;
      WAIT UNTIL falling_edge(clk);
      s_axis_tdata <= w.data; s_axis_tkeep <= w.keep;
      s_axis_tuser <= w.user; s_axis_tlast <= w.last;
      s_axis_tvalid <= '1';
      FOR c IN 1 TO cycles LOOP
        WAIT UNTIL rising_edge(clk);
        IF s_axis_tready = '1' THEN
          bad := TRUE;
        END IF;
      END LOOP;
      WAIT UNTIL falling_edge(clk);
      s_axis_tvalid <= '0';
      check(NOT bad, tag & ": DUT accepted a new packet while busy");
    END;

    IMPURE FUNCTION port_valid(p : NATURAL) RETURN STD_LOGIC IS
    BEGIN
      CASE p IS
        WHEN 0 => RETURN m_axis_0_tvalid;
        WHEN 1 => RETURN m_axis_1_tvalid;
        WHEN 2 => RETURN m_axis_2_tvalid;
        WHEN 3 => RETURN m_axis_3_tvalid;
        WHEN OTHERS => RETURN m_axis_event_tvalid;
      END CASE;
    END;

    PROCEDURE wait_valid(p : NATURAL; tag : STRING) IS
      VARIABLE ok : BOOLEAN := FALSE;
      VARIABLE cyc : NATURAL := 0;
    BEGIN
      WHILE NOT ok AND cyc <= 200 LOOP
        WAIT UNTIL rising_edge(clk);
        ok := (port_valid(p) = '1');
        cyc := cyc + 1;
      END LOOP;
      check(ok, tag & ": TVALID not asserted");
      IF NOT ok THEN
        abort_test := TRUE;
        do_reset;
      END IF;
    END;

    PROCEDURE cfg_pca IS
    BEGIN
      set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
      commit_enable;
    END;

    PROCEDURE cfg_v6 IS
    BEGIN
      set_rule(1, X"86DD", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80006601");
      commit_enable;
    END;

    PROCEDURE cfg_default(act : STD_LOGIC_VECTOR(31 DOWNTO 0)) IS
    BEGIN
      reg_write(X"008", act, "1111");
      commit_enable;
    END;

  BEGIN
    ------------------------------------------------------------------ старт
    rst_n <= '0';
    WAIT FOR 205 ns;
    WAIT UNTIL falling_edge(clk);
    rst_n <= '1';
    WAIT UNTIL rising_edge(clk);
    WAIT UNTIL rising_edge(clk);

    ------------------------------------------------ T-001: значения после сброса
    begin_test(1, "default register values after reset");
    axi_rd(X"00C", d); check(d = X"00010000", "T-001 VERSION");
    axi_rd(X"004", d); check(d = X"00000000", "T-001 STATUS");
    axi_rd(X"000", d); check(d = X"00000000", "T-001 CONTROL");
    axi_rd(X"008", d); check(d = X"00000000", "T-001 DEFAULT_ACTION");
    axi_rd(X"114", d); check(d = X"00000000", "T-001 HIT_COUNTER(0)");
    axi_rd(X"100", d); check(d = X"00000000", "T-001 ETHER_VALUE(0)");
    axi_rd(X"110", d); check(d = X"00000000", "T-001 ACTION(0)");
    end_test(1);

    ------------------------------------------------ T-002: слияние WSTRB
    begin_test(2, "WSTRB byte merge");
    reg_write(X"10C", X"11223344", "1111");
    reg_write(X"10C", X"AABBCCDD", "0101");
    axi_rd(X"10C", d); check(d = X"11BB33DD", "T-002 WSTRB merge");
    end_test(2);

    ------------------------------------------------ T-003: WSTRB=0000
    begin_test(3, "WSTRB=0000 keeps value");
    reg_write(X"10C", X"11223344", "1111");
    reg_write(X"10C", X"FFFFFFFF", "0000");
    axi_rd(X"10C", d); check(d = X"11223344", "T-003 value must not change");
    end_test(3);

    ------------------------------------------------ T-004: RO/резерв/адреса
    begin_test(4, "RO, reserved and unknown addresses");
    axi_wr(X"00C", X"DEADBEEF", "1111");
    axi_wr(X"114", X"11111111", "1111");
    axi_wr(X"118", X"12345678", "1111");
    axi_rd(X"00C", d); check(d = X"00010000", "T-004 VERSION RO");
    axi_rd(X"114", d); check(d = X"00000000", "T-004 HIT_COUNTER RO");
    axi_rd(X"118", d); check(d = X"00000000", "T-004 reserved read");
    axi_rd(X"3FC", d); check(d = X"00000000", "T-004 unknown address");
    axi_rd(X"103", d); check(d = X"00000000", "T-004 unaligned address");
    end_test(4);

    ------------------------------------------------ T-005: CONTROL
    begin_test(5, "CONTROL readback and command bits");
    reg_write(X"000", X"00000001", "1111");
    axi_rd(X"000", d); check(d = X"00000001", "T-005 ENABLE reflected");
    reg_write(X"000", X"00000003", "1111");
    axi_rd(X"000", d); check(d = X"00000001", "T-005 COMMIT reads 0");
    reg_write(X"000", X"00000005", "1111");
    axi_rd(X"000", d); check(d = X"00000001", "T-005 CLEAR reads 0");
    reg_write(X"000", X"00000000", "1111");
    axi_rd(X"000", d); check(d = X"00000000", "T-005 ENABLE cleared");
    end_test(5);

    ------------------------------------------------ T-006: ENABLE=0
    begin_test(6, "packet blocked while ENABLE=0");
    mk_words(C_PC_A, C_PC_A'LENGTH, X"ABCD", FALSE, pkt, pn);
    WAIT UNTIL falling_edge(clk);
    s_axis_tdata <= pkt(0).data; s_axis_tkeep <= pkt(0).keep;
    s_axis_tuser <= pkt(0).user; s_axis_tlast <= pkt(0).last;
    s_axis_tvalid <= '1';
    FOR c IN 1 TO 50 LOOP
      WAIT UNTIL rising_edge(clk);
      IF s_axis_tready = '1' THEN
        check(FALSE, "T-006 packet accepted while ENABLE=0");
        EXIT;
      END IF;
    END LOOP;
    WAIT UNTIL falling_edge(clk);
    s_axis_tvalid <= '0';
    axi_rd(X"00C", d); check(d = X"00010000", "T-006 registers accessible");
    end_test(6);

    ------------------------------------------------ T-007: сброс посреди пакета
    begin_test(7, "reset in the middle of a packet");
    cfg_pca;
    mk_words(C_PC_A, C_PC_A'LENGTH, X"ABCD", FALSE, pkt, pn);
    WAIT UNTIL falling_edge(clk);
    s_axis_tdata <= pkt(0).data; s_axis_tkeep <= pkt(0).keep;
    s_axis_tuser <= pkt(0).user; s_axis_tlast <= pkt(0).last;
    s_axis_tvalid <= '1';
    WAIT UNTIL rising_edge(clk);
    check(s_axis_tready = '1', "T-007 first word not accepted");
    WAIT UNTIL falling_edge(clk);
    s_axis_tvalid <= '0';
    rst_n <= '0';
    FOR c IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
    WAIT UNTIL falling_edge(clk);
    rst_n <= '1';
    WAIT UNTIL rising_edge(clk);
    FOR c IN 1 TO 50 LOOP
      WAIT UNTIL rising_edge(clk);
      check(m_axis_0_tvalid = '0' AND m_axis_1_tvalid = '0' AND
            m_axis_2_tvalid = '0' AND m_axis_3_tvalid = '0' AND
            m_axis_event_tvalid = '0', "T-007 output active after reset");
    END LOOP;
    axi_rd(X"00C", d); check(d = X"00010000", "T-007 VERSION after reset");
    axi_rd(X"000", d); check(d = X"00000000", "T-007 ENABLE=0 after reset");
    axi_rd(X"114", d); check(d = X"00000000", "T-007 HIT_COUNTER after reset");
    axi_rd(X"100", d); check(d = X"00000000", "T-007 rule map after reset");
    sh_regs := (OTHERS => (OTHERS => '0'));
    ac_regs := (OTHERS => (OTHERS => '0'));
    def_shadow := (OTHERS => '0'); def_active := (OTHERS => '0');
    hit_exp := (0, 0, 0, 0);
    end_test(7);

    ------------------------------------------------ T-008: независимость AW/W
    begin_test(8, "AW/W independence, three orders");
    axi_wr(X"10C", X"11111111", "1111", 0, 0, 0, "101");
    axi_rd(X"10C", d, 0, "011"); check(d = X"11111111", "T-008 simultaneous AW/W");
    axi_wr(X"10C", X"22222222", "1111", 0, 4, 0, "101");
    axi_rd(X"10C", d, 0, "011"); check(d = X"22222222", "T-008 AW first");
    axi_wr(X"10C", X"33333333", "1111", 4, 0, 0, "101");
    axi_rd(X"10C", d, 0, "011"); check(d = X"33333333", "T-008 W first");
    end_test(8);

    ------------------------------------------------ T-009: задержка B/R, фиксация чтения
    begin_test(9, "B/R delayed ready and read capture at AR");
    axi_wr(X"10C", X"AAAA5555", "1111", 0, 0, 4);
    axi_rd(X"10C", d, 4); check(d = X"AAAA5555", "T-009 delayed B/R");

    reg_write(X"10C", X"11112222", "1111");
    axi_rd_start(X"10C");
    IF NOT abort_test THEN
      axi_wr(X"10C", X"33334444", "1111");
      IF NOT abort_test THEN
        axi_rd_wait(d, 4);
        check(d = X"11112222", "T-009 read captured at AR handshake");
        axi_rd(X"10C", d);
        check(d = X"33334444", "T-009 later value after write");
      END IF;
    END IF;
    end_test(9);

    ------------------------------------------------ T-010: паузы источника
    begin_test(10, "source pauses 1 and 3 cycles; one count per word");
    cfg_pca;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn, 1, 1, 3);
    wait_service;
    check_counters("T-010");
    check_status('0', '0', "T-010");
    end_test(10);

    ------------------------------------------------ T-011: READY=0 при VALID=1
    begin_test(11, "receiver holds READY=0; VALID and payload stable");
    cfg_pca;
    set_hold(2);
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);

    wait_valid(2, "T-011 first word");
    sd := m_axis_2_tdata; sk := m_axis_2_tkeep;
    su := m_axis_2_tuser; sl := m_axis_2_tlast;
    FOR c IN 1 TO 5 LOOP
      WAIT UNTIL rising_edge(clk);
      check(m_axis_2_tvalid = '1', "T-011 VALID dropped while READY=0");
      check(m_axis_2_tdata = sd AND m_axis_2_tkeep = sk AND
            m_axis_2_tuser = su AND m_axis_2_tlast = sl,
            "T-011 payload changed while READY=0");
    END LOOP;

    clear_hold(2);
    force_ready(2, '1');
    cyc := 0;
    WHILE mon_data_cnt < 1 AND cyc < 200 LOOP
      WAIT UNTIL rising_edge(clk);
      cyc := cyc + 1;
    END LOOP;
    check(mon_data_cnt >= 1, "T-011 first word not delivered");

    force_ready(2, '0');
    wait_valid(2, "T-011 second word");
    sd := m_axis_2_tdata; sk := m_axis_2_tkeep;
    su := m_axis_2_tuser; sl := m_axis_2_tlast;
    FOR c IN 1 TO 5 LOOP
      WAIT UNTIL rising_edge(clk);
      check(m_axis_2_tvalid = '1', "T-011 VALID dropped before second word");
      check(m_axis_2_tdata = sd AND m_axis_2_tkeep = sk AND
            m_axis_2_tuser = su AND m_axis_2_tlast = sl,
            "T-011 payload changed before second word");
    END LOOP;

    force_ready(2, '1');
    wait_service;
    release_ready(2);
    check_counters("T-011");
    check_status('0', '0', "T-011");
    end_test(11);

    ------------------------------------------------ T-012: случайные паузы
    begin_test(12, "integrity under random pauses of all participants");
    bp_rand <= (OTHERS => '1');
    cfg_pca;
    set_rule(1, X"86DD", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80006601");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"1234", FALSE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    mk_words(C_VLAN1_V6, C_VLAN1_V6'LENGTH, X"00FF", FALSE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    check_counters("T-012");
    check_status('0', '0', "T-012");
    end_test(12);

    ------------------------------------------------ T-013: untagged PC-A
    begin_test(13, "untagged IPv4/UDP -> m_axis_2, class 0x5A");
    cfg_pca;
    mk_words(C_PC_A, C_PC_A'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-013");
    check_status('0', '0', "T-013");
    end_test(13);

    ------------------------------------------------ T-014: один VLAN
    begin_test(14, "Ethernet parsing with TPID 0x8100");
    cfg_pca;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"1234", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-014");
    check_status('0', '0', "T-014");
    end_test(14);

    ------------------------------------------------ T-015: два VLAN
    begin_test(15, "two tags 0x88A8 + 0x8100");
    cfg_pca;
    mk_words(C_VLAN2, C_VLAN2'LENGTH, X"3456", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-015");
    check_status('0', '0', "T-015");
    end_test(15);

    ------------------------------------------------ T-016: IPv6
    begin_test(16, "IPv6/UDP: Next Header and port from L4=O+40");
    cfg_v6;
    mk_words(C_VLAN1_V6, C_VLAN1_V6'LENGTH, X"00FF", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-016");
    check_status('0', '0', "T-016");
    end_test(16);

    ------------------------------------------------ T-017: IPv4 IHL=6
    begin_test(17, "extended IPv4 header, IHL=6");
    cfg_pca;
    mk_words(C_VLAN1_IHL6, C_VLAN1_IHL6'LENGTH, X"AB00", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-017");
    check_status('0', '0', "T-017");
    end_test(17);

    ------------------------------------------------ T-018: protocol сохранён, port=0
    begin_test(18, "IPv4 protocol=47, port=0; rule 2 -> m_axis_3");
    set_rule(2, X"0800", X"FFFF", X"2F", X"FF", X"0000", X"FFFF", X"80007703");
    commit_enable;
    mk_words(C_VLAN1_GRE, C_VLAN1_GRE'LENGTH, X"AB00", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-018");
    check_status('0', '0', "T-018");
    end_test(18);

    ------------------------------------------------ T-019: не-IP и default
    begin_test(19, "non-IP: protocol=0, port=0; default and rule");
    cfg_default(X"00007E02");
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"BE01", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-019a");

    set_rule(0, X"0000", X"0000", X"00", X"FF", X"0000", X"FFFF", X"80005503");
    commit_enable;
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"BE01", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-019b");
    check_status('0', '0', "T-019");
    end_test(19);

    ------------------------------------------------ T-020: невалидный IPv4
    begin_test(20, "invalid header: IHL=4 and Version=5");
    cfg_default(X"00001D01");
    mk_words(C_VLAN1_BAD_IHL, C_VLAN1_BAD_IHL'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-020a");
    mk_words(C_VLAN1_BAD_VER, C_VLAN1_BAD_VER'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-020b");
    check_status('0', '0', "T-020");
    end_test(20);

    ------------------------------------------------ T-021: дыра KEEP и усечение
    begin_test(21, "missing port byte and truncated header");
    cfg_default(X"00001F01");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    pkt(2).keep := X"FF3C";              -- байты 40-41 (порт) отсутствуют
    pkt(2).last := '1';
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-021a");
    mk_words(C_TRUNC18, C_TRUNC18'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-021b");
    check_status('0', '0', "T-021");
    end_test(21);

    ------------------------------------------------ T-022: приоритет правила + порт 0
    begin_test(22, "lowest matching rule index wins; port 0 routing");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
    set_rule(2, X"0000", X"0000", X"00", X"00", X"0000", X"0000", X"80007703");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-022");
    check_status('0', '0', "T-022");

    -- Дополнительная проверка: маршрут в порт 0 при том же совпадении полей.
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A00");  -- route=0, class=0x5A
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-022 port 0");
    check_status('0', '0', "T-022 port 0");
    -- Восстановить правило 0 (route=2) для последующих тестов
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
    commit_enable;
    end_test(22);

    ------------------------------------------------ T-023: wildcard правила 3
    begin_test(23, "rule 3 with zero masks = wildcard");
    set_rule(3, X"0000", X"0000", X"00", X"00", X"0000", X"0000", X"80003301");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-023");
    check_status('0', '0', "T-023");
    end_test(23);

    ------------------------------------------------ T-024: частичная маска порта
    begin_test(24, "partial port mask 0xFFF0: match and mismatch");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B0", X"FFF0", X"80005A02");
    cfg_default(X"00004400");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-024a");
    mk_words(C_VLAN1_C0, C_VLAN1_C0'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-024b");
    check_status('0', '0', "T-024");
    end_test(24);

    ------------------------------------------------ T-025: COMMIT и DEFAULT snapshot
    begin_test(25, "COMMIT and DEFAULT_ACTION captured per packet");
    -- Пакет 1: стартуем со старым правилом, затем меняем правило и DEFAULT,
    -- выполняем COMMIT, не прерывая приём. Текущий пакет должен остаться
    -- привязанным к снимку, сделанному в начале пакета.
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
    reg_write(X"008", X"0000E103", "1111");       -- default: route3, class 0xE1
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send_word(pkt(0));

    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80001100");
    reg_write(X"008", X"0000E201", "1111");       -- default: route1, class 0xE2
    commit_enable;

    axis_send_from(pkt, pn, 1);
    wait_service;
    check_counters("T-025 current packet uses old rule");

    -- Пакет 2: новое правило уже активно.
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-025 next packet uses new rule");

    -- Пакет 3: снимок DEFAULT_ACTION. Правило выключено, пакет не-IP.
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"00001100");
    reg_write(X"008", X"0000E201", "1111");       -- default: route1, class 0xE2
    commit_enable;
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"BE01", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send_word(pkt(0));

    reg_write(X"008", X"0000E302", "1111");       -- default: route2, class 0xE3
    commit_enable;

    axis_send_from(pkt, pn, 1);
    wait_service;
    check_counters("T-025 default snapshot (old default)");

    -- Пакет 4: новый DEFAULT_ACTION.
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"BE01", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-025 default after commit");
    check_status('0', '0', "T-025");
    end_test(25);

    ------------------------------------------------ T-026: PC-B default drop
    begin_test(26, "PC-B: default drop -> EVENT 0x000043A1");
    cfg_default(X"0000A107");
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-026");
    check_status('0', '0', "T-026");
    end_test(26);

    ------------------------------------------------ T-027: drop-правило
    begin_test(27, "drop rule: rule index and HIT_COUNTER");
    set_rule(1, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80009907");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-027");
    check_status('0', '0', "T-027");
    end_test(27);

    ------------------------------------------------ T-028: ровно 128 слов
    begin_test(28, "exactly 128 words, TLAST on word 128; per-word TUSER");
    cfg_pca;
    FOR i IN big128'RANGE LOOP big128(i) := X"00"; END LOOP;
    FOR i IN C_VLAN1'RANGE LOOP big128(i) := C_VLAN1(i); END LOOP;
    mk_words(big128, 2048, X"0000", TRUE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-028");
    check_status('0', '0', "T-028");
    end_test(28);

    ------------------------------------------------ T-029: overflow 130 слов
    begin_test(29, "130 words without TLAST at 128 -> overflow and recovery");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
    cfg_default(X"00005E01");
    FOR i IN big130'RANGE LOOP big130(i) := X"00"; END LOOP;
    FOR i IN C_VLAN1'RANGE LOOP big130(i) := C_VLAN1(i); END LOOP;
    mk_words(big130, 2080, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-029 overflow");
    check_status('0', '1', "T-029 overflow status");

    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_status('0', '0', "T-029 overflow cleared");
    check_counters("T-029 after recovery");
    end_test(29);

    ------------------------------------------------ T-030: BUSY
    begin_test(30, "BUSY during reception and held output");
    cfg_pca;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send_word(pkt(0));

    check_status('1', '0', "T-030 BUSY during reception");
    IF NOT abort_test THEN
      axis_send_from(pkt, pn, 1);
      wait_service;
      check_counters("T-030 after reception");
      check_status('0', '0', "T-030 after reception");
    END IF;

    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    set_hold(2);
    axis_send(pkt, pn);
    wait_valid(2, "T-030 output");
    check_status('1', '0', "T-030 BUSY during held output");
    clear_hold(2);
    wait_service;
    check_counters("T-030 after output");
    check_status('0', '0', "T-030 final");
    end_test(30);

    ------------------------------------------------ T-031: CLEAR и WSTRB команд
    begin_test(31, "CLEAR_COUNTERS and command bits only with WSTRB(0)=1");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
    reg_write(X"000", X"00000001", "0001");       -- только ENABLE
    reg_write(X"000", X"00000003", "1110");       -- COMMIT не должен выполниться
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);                          -- активных правил нет -> порт 0
    wait_service;
    check_counters("T-031 no commit");

    reg_write(X"000", X"00000003", "0001");       -- COMMIT + ENABLE
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-031 after commit");

    reg_write(X"000", X"00000005", "1111");       -- CLEAR_COUNTERS
    check_counters("T-031 after clear");

    do_reset;
    axi_rd(X"000", d); check(d = X"00000000", "T-031 CONTROL after reset");
    axi_rd(X"114", d); check(d = X"00000000", "T-031 counters after reset");
    axi_rd(X"100", d); check(d = X"00000000", "T-031 rule map after reset");
    end_test(31);

    ------------------------------------------------ T-032: фоновый чекер
    begin_test(32, "random pauses, all outputs, per-word TUSER");
    bp_rand <= (OTHERS => '1');
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80005A02");
    set_rule(1, X"86DD", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80006601");
    set_rule(2, X"0800", X"FFFF", X"2F", X"FF", X"0000", X"FFFF", X"80007703");
    cfg_default(X"00000000");

    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", TRUE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    mk_words(C_VLAN2, C_VLAN2'LENGTH, X"0000", TRUE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    mk_words(C_VLAN1_V6, C_VLAN1_V6'LENGTH, X"0000", TRUE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    mk_words(C_VLAN1_GRE, C_VLAN1_GRE'LENGTH, X"0000", TRUE, pkt, pn);
    run_packet(pkt, pn, 2);
    wait_service;
    check_counters("T-032");
    check_status('0', '0', "T-032");
    end_test(32);

    ------------------------------------------------ T-033: TCP port
    begin_test(33, "TCP protocol=6: destination port from L4+2");
    set_rule(0, X"0800", X"FFFF", X"06", X"FF", X"1F90", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_TCP_VLAN1, C_TCP_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-033");
    check_status('0', '0', "T-033");
    end_test(33);

    ------------------------------------------------ T-034: IHL=15
    begin_test(34, "IPv4 IHL=15: L4=O+60");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_IHL15_VLAN1, C_IHL15_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-034");
    check_status('0', '0', "T-034");
    end_test(34);

    ------------------------------------------------ T-035: single 0x88A8
    begin_test(35, "single VLAN tag with TPID 0x88A8");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_88A8, C_VLAN1_88A8'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-035");
    check_status('0', '0', "T-035");
    end_test(35);

    ------------------------------------------------ T-036: MAC independence
    begin_test(36, "MAC addresses do not participate in rule selection");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_MAC2, C_VLAN1_MAC2'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-036");
    check_status('0', '0', "T-036");
    end_test(36);

    ------------------------------------------------ T-037: disabled rule
    begin_test(37, "disabled rule must not be selected");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"00000003");
    set_rule(1, X"0000", X"0000", X"00", X"00", X"0000", X"0000", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-037");
    check_status('0', '0', "T-037");
    end_test(37);

    ------------------------------------------------ T-038: exactly 128 without TLAST
    begin_test(38, "128 words without TLAST -> overflow at boundary");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    cfg_default(X"00000001");
    FOR i IN big130'RANGE LOOP big130(i) := X"00"; END LOOP;
    FOR i IN C_VLAN1'RANGE LOOP big130(i) := C_VLAN1(i); END LOOP;
    mk_words(big130, 2064, X"0000", FALSE, pkt, pn);  -- 129 words, TLAST on 129th
    run_packet(pkt, pn);
    wait_service;
    check_status('0', '1', "T-038 overflow set");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_status('0', '0', "T-038 overflow cleared");
    check_counters("T-038 after recovery");
    end_test(38);

    ------------------------------------------------ T-039: EtherType mask
    begin_test(39, "nonzero EtherType mask is applied");
    set_rule(0, X"0A00", X"F0FF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-039");
    check_status('0', '0', "T-039");
    end_test(39);

    ------------------------------------------------ T-040: protocol mask
    begin_test(40, "nonzero protocol mask is applied");
    set_rule(0, X"0800", X"FFFF", X"01", X"0F", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"ABCD", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-040");
    check_status('0', '0', "T-040");
    end_test(40);

    ------------------------------------------------ T-041: BUSY during event
    begin_test(41, "BUSY=1 while event waits for READY");
    cfg_default(X"00000105");  -- route=1, drop=1, class=0x01
    set_hold(4);               -- event READY=0
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send(pkt, pn);
    wait_valid(4, "T-041 event");
    check_status('1', '0', "T-041 BUSY during event wait");
    clear_hold(4);
    wait_service;
    check_status('0', '0', "T-041 after event");
    check_counters("T-041");
    end_test(41);

    ------------------------------------------------ T-042: reserved bits
    begin_test(42, "reserved bits and RO fields read as zero");
    reg_write(X"008", X"FFFFFFFF", "1111");
    axi_rd(X"008", d); check(d = X"0000FF07", "T-042 DEFAULT_ACTION reserved bits");
    reg_write(X"110", X"FFFFFFFF", "1111");
    axi_rd(X"110", d); check(d = X"8000FF07", "T-042 ACTION reserved bits");
    reg_write(X"100", X"FFFFFFFF", "1111");
    axi_rd(X"100", d); check(d = X"0000FFFF", "T-042 ETHER_VALUE upper half");
    reg_write(X"104", X"FFFFFFFF", "1111");
    axi_rd(X"104", d); check(d = X"0000FFFF", "T-042 ETHER_MASK upper half");
    reg_write(X"108", X"FFFFFFFF", "1111");
    axi_rd(X"108", d); check(d = X"0000FFFF", "T-042 IP_PROTOCOL all fields");
    reg_write(X"10C", X"FFFFFFFF", "1111");
    axi_rd(X"10C", d); check(d = X"FFFFFFFF", "T-042 DST_PORT all 32 bits");
    reg_write(X"000", X"FFFFFFFF", "1111");
    axi_rd(X"000", d); check(d = X"00000001", "T-042 CONTROL reserved/command bits");
    reg_write(X"004", X"FFFFFFFF", "1111");
    axi_rd(X"004", d); check(d = X"00000000", "T-042 STATUS is read-only");
    end_test(42);

    ------------------------------------------------ T-043: reserved addresses
    begin_test(43, "reserved and unknown writes do not alias");
    reg_write(X"100", X"00000800", "1111");
    reg_write(X"110", X"80005A02", "1111");
    axi_wr(X"118", X"FFFFFFFF", "1111");
    axi_wr(X"11C", X"FFFFFFFF", "1111");
    axi_wr(X"180", X"FFFFFFFF", "1111");
    axi_wr(X"3FC", X"FFFFFFFF", "1111");
    axi_rd(X"118", d); check(d = X"00000000", "T-043 reserved 0x118");
    axi_rd(X"11C", d); check(d = X"00000000", "T-043 reserved 0x11C");
    axi_rd(X"180", d); check(d = X"00000000", "T-043 address beyond rule map");
    axi_rd(X"3FC", d); check(d = X"00000000", "T-043 unknown address");
    axi_rd(X"100", d); check(d = X"00000800", "T-043 ETHER_VALUE intact");
    axi_rd(X"110", d); check(d = X"80005A02", "T-043 ACTION intact");
    end_test(43);

    ------------------------------------------------ T-044: unaligned addresses
    begin_test(44, "unaligned addresses read zero and do not alias");
    reg_write(X"100", X"00000800", "1111");
    axi_rd(X"101", d); check(d = X"00000000", "T-044 read 0x101");
    axi_rd(X"102", d); check(d = X"00000000", "T-044 read 0x102");
    axi_rd(X"103", d); check(d = X"00000000", "T-044 read 0x103");
    axi_wr(X"101", X"DEADBEEF", "1111");
    axi_wr(X"102", X"DEADBEEF", "1111");
    axi_wr(X"103", X"DEADBEEF", "1111");
    axi_rd(X"100", d); check(d = X"00000800", "T-044 ETHER_VALUE intact");
    reg_write(X"10C", X"11223344", "1111");
    axi_wr(X"10D", X"DEADBEEF", "1111");
    axi_rd(X"10C", d); check(d = X"11223344", "T-044 DST_PORT intact");
    axi_rd(X"101", d); check(d = X"00000000", "T-044 0x101 still zero");
    axi_rd(X"102", d); check(d = X"00000000", "T-044 0x102 still zero");
    axi_rd(X"103", d); check(d = X"00000000", "T-044 0x103 still zero");
    end_test(44);

    ------------------------------------------------ T-045: COMMIT/CLEAR
    begin_test(45, "COMMIT independent of ENABLE; CLEAR requires WSTRB(0)");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    reg_write(X"000", X"00000002", "1111");   -- COMMIT only, ENABLE=0
    reg_write(X"000", X"00000001", "1111");   -- ENABLE only
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-045 commit without enable");
    check_status('0', '0', "T-045");

    reg_write(X"000", X"00000004", "1110");   -- CLEAR with WSTRB(0)=0
    check_counters("T-045 clear ignored without WSTRB(0)");
    reg_write(X"000", X"00000005", "0001");   -- CLEAR + ENABLE with WSTRB(0)=1
    check_counters("T-045 clear applied");
    end_test(45);

    ------------------------------------------------ T-046: masks
    begin_test(46, "zero masks and value bits outside masks");
    -- A: protocol mask 0, value 0xFF
    set_rule(0, X"0800", X"FFFF", X"FF", X"00", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-046 protocol mask zero");
    -- B: port mask 0, value 0xFFFF
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"FFFF", X"0000", X"80000003");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-046 port mask zero");
    -- C: value bits outside nonzero masks
    set_rule(0, X"0800", X"FFFF", X"F1", X"0F", X"12BF", X"FFF0", X"80000001");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-046 value outside mask");
    check_status('0', '0', "T-046");
    end_test(46);

    ------------------------------------------------ T-047: UDP -> non-IP
    begin_test(47, "UDP then non-IP: protocol and port reset to zero");
    cfg_default(X"00000001");                 -- route 1, class 0
    set_rule(0, X"88B5", X"FFFF", X"00", X"FF", X"0000", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-047 UDP uses default");
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-047 non-IP matches protocol/port zero");
    check_status('0', '0', "T-047");
    end_test(47);

    ------------------------------------------------ T-048: UDP -> GRE
    begin_test(48, "UDP then GRE: port resets to zero");
    cfg_default(X"00000001");
    set_rule(0, X"0800", X"FFFF", X"2F", X"FF", X"0000", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-048 UDP uses default");
    mk_words(C_VLAN1_GRE, C_VLAN1_GRE'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-048 GRE matches port zero");
    check_status('0', '0', "T-048");
    end_test(48);

    ------------------------------------------------ T-049: IHL transitions
    begin_test(49, "IPv4 IHL transitions 6 -> 5 -> 15 -> 5");
    cfg_default(X"00000001");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_IHL6, C_VLAN1_IHL6'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-049 IHL=6");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-049 IHL=5");
    mk_words(C_IHL15_VLAN1, C_IHL15_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-049 IHL=15");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-049 IHL=5 again");
    check_status('0', '0', "T-049");
    end_test(49);

    ------------------------------------------------ T-050: IPv4/IPv6 state
    begin_test(50, "IPv4 -> IPv6 -> IPv4 state isolation");
    cfg_default(X"00000001");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    set_rule(1, X"86DD", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000003");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-050 IPv4 first");
    mk_words(C_VLAN1_V6, C_VLAN1_V6'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-050 IPv6");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-050 IPv4 again");
    check_status('0', '0', "T-050");
    end_test(50);

    ------------------------------------------------ T-051: nonzero TCI
    begin_test(51, "nonzero VLAN TCI is ignored");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_TCI, C_VLAN1_TCI'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-051");
    check_status('0', '0', "T-051");
    end_test(51);

    ------------------------------------------------ T-052: one-word packet
    begin_test(52, "single-word non-IP packets and TLAST on first word");
    -- Прогоняем двухсловный non-IP пакет, чтобы возможное чтение за границей
    -- однословного пакета видело известный non-IP шаблон, а не данные
    -- предыдущего теста (VLAN1_TCI, где на смещении 16 лежит 0x0800).
    cfg_default(X"00000001");                 -- route 1, class 0
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-052 scrub");
    mk_words(C_PC_B14, C_PC_B14'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-052 14-byte single word");
    mk_words(C_PC_B16, C_PC_B16'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-052 16-byte single word");
    check_status('0', '0', "T-052");
    end_test(52);

    ------------------------------------------------ T-053: truncated UDP
    begin_test(53, "truncated UDP header: port bytes are mandatory");
    cfg_default(X"00001D01");                 -- route 1, class 0x1D
    mk_words(C_VLAN1_UDP_TRUNC, C_VLAN1_UDP_TRUNC'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-053 no UDP header");
    mk_words(C_VLAN1_UDP_PARTIAL, C_VLAN1_UDP_PARTIAL'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-053 partial destination port");
    check_status('0', '0', "T-053");
    end_test(53);

    ------------------------------------------------ T-054: IPv6 validity
    begin_test(54, "IPv6 version and header presence");
    cfg_default(X"00001D01");
    mk_words(C_VLAN1_V6_BADVER, C_VLAN1_V6_BADVER'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-054 bad IPv6 version");
    mk_words(C_VLAN1_V6_TRUNC, C_VLAN1_V6_TRUNC'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-054 truncated IPv6 header");
    check_status('0', '0', "T-054");
    end_test(54);

    ------------------------------------------------ T-055: invalid + rule
    begin_test(55, "invalid header matching rule uses DEFAULT and no hit");
    cfg_default(X"00001D01");
    set_rule(0, X"0800", X"FFFF", X"00", X"00", X"0000", X"0000", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_BAD_IHL, C_VLAN1_BAD_IHL'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-055 bad IHL with matching rule");
    mk_words(C_VLAN1_BAD_VER, C_VLAN1_BAD_VER'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-055 bad version with matching rule");
    check_status('0', '0', "T-055");
    end_test(55);

    ------------------------------------------------ T-056: overflow + invalid
    begin_test(56, "overflow and invalid together set both flags");
    cfg_default(X"00000001");                 -- route 1, class 0
    FOR i IN big130'RANGE LOOP big130(i) := X"00"; END LOOP;
    FOR i IN C_VLAN1_BAD_IHL'RANGE LOOP big130(i) := C_VLAN1_BAD_IHL(i); END LOOP;
    mk_words(big130, 2080, X"0000", FALSE, pkt, pn);  -- 130 words, TLAST on 130th
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-056 overflow+invalid");
    check_status('0', '1', "T-056 overflow status");
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_status('0', '0', "T-056 overflow cleared");
    check_counters("T-056 recovery");
    end_test(56);

    ------------------------------------------------ T-057: event blocks input
    begin_test(57, "event pending blocks new packet acceptance");
    cfg_default(X"00000105");                 -- route 1, drop 1, class 0x01
    set_hold(4);
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send(pkt, pn);
    wait_valid(4, "T-057 event");
    check_status('1', '0', "T-057 BUSY while event pending");
    mk_words(C_PC_B14, C_PC_B14'LENGTH, X"0000", FALSE, pkt, pn);
    check_input_blocked(20, pkt(0), "T-057");
    clear_hold(4);
    wait_service;
    check_counters("T-057");
    check_status('0', '0', "T-057 after event");
    end_test(57);

    ------------------------------------------------ T-058: other READY
    begin_test(58, "non-selected READY=0 does not block selected output");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    set_hold(0); set_hold(1); set_hold(3); set_hold(4);
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-058");
    check_status('0', '0', "T-058");
    clear_hold(0); clear_hold(1); clear_hold(3); clear_hold(4);
    end_test(58);

    ------------------------------------------------ T-059: reset state
    begin_test(59, "reset clears active rules, default and overflow");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    cfg_default(X"00000003");                 -- route 3, class 0
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-059 rule active before reset");

    do_reset;                                 -- DUT and shadow model reset
    reg_write(X"000", X"00000001", "1111");   -- ENABLE only, no COMMIT
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-059 active/default cleared");
    check_status('0', '0', "T-059 after reset");

    cfg_default(X"00000001");
    FOR i IN big130'RANGE LOOP big130(i) := X"00"; END LOOP;
    FOR i IN C_VLAN1'RANGE LOOP big130(i) := C_VLAN1(i); END LOOP;
    mk_words(big130, 2064, X"0000", FALSE, pkt, pn);  -- 129 words
    run_packet(pkt, pn);
    wait_service;
    check_status('0', '1', "T-059 overflow set");
    do_reset;
    check_status('0', '0', "T-059 overflow cleared by reset");
    check_counters("T-059 counters after reset");
    end_test(59);

    ------------------------------------------------ T-060: before TLAST
    begin_test(60, "no output before TLAST (store-and-forward)");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send_word(pkt(0));
    check_no_output(20, "T-060 first word only");
    axis_send_from(pkt, pn, 1);
    wait_service;
    check_counters("T-060");
    check_status('0', '0', "T-060");
    end_test(60);

    ------------------------------------------------ T-061: two tags 8100
    begin_test(61, "two tags 0x8100 + 0x8100");
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN2_81_81, C_VLAN2_81_81'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-061");
    check_status('0', '0', "T-061");
    end_test(61);

    ------------------------------------------------ T-062: rule snapshot
    begin_test(62, "active rule and default snapshot at first accepted word");
    -- Старое правило: route 2, class 0. После первого слова пакета меняем
    -- action на route 3 и COMMIT. Текущий пакет обязан использовать снимок
    -- (PC-04), следующий — новое правило.
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send_word(pkt(0));
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000003");
    commit_enable;
    axis_send_from(pkt, pn, 1);
    wait_service;
    check_counters("T-062 old rule snapshot");
    check_status('0', '0', "T-062 after old-rule packet");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-062 new rule for next packet");
    check_status('0', '0', "T-062 after new-rule packet");

    -- То же для DEFAULT_ACTION: non-IP пакет не совпадает с правилом 0,
    -- поэтому использует default, зафиксированный на первом слове.
    cfg_default(X"00000001");                  -- route 1, class 0
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send_word(pkt(0));
    cfg_default(X"00000003");                  -- route 3, class 0
    axis_send_from(pkt, pn, 1);
    wait_service;
    check_counters("T-062 old default snapshot");
    check_status('0', '0', "T-062 after old-default packet");
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-062 new default for next packet");
    check_status('0', '0', "T-062");
    end_test(62);

    ------------------------------------------------ T-063: reset during held output/event
    begin_test(63, "reset during held output and held event");
    -- Внимание: удержание данных при TREADY=0 уже нарушено Bug 2, поэтому
    -- первая половина теста диагностическая. Чистой является проверка сброса
    -- удержанного события (событийный выход корректно держит VALID по T-041).
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    set_hold(2);
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send(pkt, pn);
    wait_valid(2, "T-063 output");
    check_status('1', '0', "T-063 BUSY output");
    rst_n <= '0';
    FOR c IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
    check(m_axis_0_tvalid = '0' AND m_axis_1_tvalid = '0' AND
          m_axis_2_tvalid = '0' AND m_axis_3_tvalid = '0' AND
          m_axis_event_tvalid = '0', "T-063 output active during reset");
    WAIT UNTIL falling_edge(clk);
    rst_n <= '1';
    WAIT UNTIL rising_edge(clk);
    WAIT UNTIL rising_edge(clk);
    check(m_axis_2_tvalid = '0', "T-063 output VALID after reset");
    check_status('0', '0', "T-063 after output reset");
    clear_hold(2);
    sh_regs := (OTHERS => (OTHERS => '0'));
    ac_regs := (OTHERS => (OTHERS => '0'));
    def_shadow := (OTHERS => '0'); def_active := (OTHERS => '0');
    hit_exp := (0, 0, 0, 0);

    cfg_default(X"00000105");                  -- route 1, drop 1, class 1
    set_hold(4);
    mk_words(C_VLAN1_B, C_VLAN1_B'LENGTH, X"0000", FALSE, pkt, pn);
    prepare_packet(pkt, pn);
    axis_send(pkt, pn);
    wait_valid(4, "T-063 event");
    check_status('1', '0', "T-063 BUSY event");
    rst_n <= '0';
    FOR c IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
    check(m_axis_event_tvalid = '0', "T-063 event active during reset");
    WAIT UNTIL falling_edge(clk);
    rst_n <= '1';
    WAIT UNTIL rising_edge(clk);
    WAIT UNTIL rising_edge(clk);
    check(m_axis_event_tvalid = '0', "T-063 event VALID after reset");
    check_status('0', '0', "T-063 after event reset");
    clear_hold(4);
    end_test(63);

    ------------------------------------------------ T-064: IPv6/TCP
    begin_test(64, "IPv6/TCP destination port from L4+2");
    set_rule(0, X"86DD", X"FFFF", X"06", X"FF", X"1F90", X"FFFF", X"80000003");
    commit_enable;
    mk_words(C_VLAN1_V6_TCP, C_VLAN1_V6_TCP'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-064");
    check_status('0', '0', "T-064");
    end_test(64);

    ------------------------------------------------ T-065: IPv6 UDP -> GRE
    begin_test(65, "IPv6 UDP then GRE: port resets to zero");
    cfg_default(X"00000001");                  -- route 1, class 0
    set_rule(0, X"86DD", X"FFFF", X"2F", X"FF", X"0000", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_V6, C_VLAN1_V6'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-065 UDP uses default");
    mk_words(C_VLAN1_V6_GRE, C_VLAN1_V6_GRE'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-065 GRE matches port zero");
    check_status('0', '0', "T-065");
    end_test(65);

    ------------------------------------------------ T-066: PROT ignored
    begin_test(66, "AWPROT/ARPROT are ignored");
    -- IF-04: PROT не участвует в декодировании. Ненулевые значения не должны
    -- мешать записи и чтению.
    axi_wr(X"008", X"0000A501", "1111", 0, 0, 0, "010");
    IF NOT abort_test THEN
      axi_rd(X"008", d, 0, "001");
      check(d = X"0000A501", "T-066 DEFAULT_ACTION via nonzero PROT");
    END IF;
    check_status('0', '0', "T-066");
    do_reset;
    end_test(66);

    ------------------------------------------------ T-067: WSTRB commands
    begin_test(67, "COMMIT/CLEAR require WSTRB(0)=1");
    -- PC-05: командные биты выполняются только при WSTRB(0)=1. Проверяем
    -- COMMIT и CLEAR с WSTRB(0)=0; классы нулевые, чтобы не смешиваться с BR-09-1.
    cfg_default(X"00000001");                 -- route 1, class 0
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    reg_write(X"000", X"00000002", "1110");   -- COMMIT, WSTRB(0)=0
    axi_rd(X"000", d);
    check(d = X"00000001", "T-067 COMMIT ignored, ENABLE kept");
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-067 COMMIT ignored");
    check_status('0', '0', "T-067 after uncommitted rule");

    reg_write(X"000", X"00000003", "1111");   -- COMMIT + ENABLE
    mk_words(C_VLAN1, C_VLAN1'LENGTH, X"0000", FALSE, pkt, pn);
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-067 committed rule");
    check_status('0', '0', "T-067 after committed rule");

    reg_write(X"000", X"00000004", "1110");   -- CLEAR, WSTRB(0)=0
    axi_rd(X"000", d);
    check(d = X"00000001", "T-067 CLEAR ignored, ENABLE kept");
    check_counters("T-067 CLEAR ignored");

    reg_write(X"000", X"00000005", "0001");   -- CLEAR + ENABLE
    axi_rd(X"000", d);
    check(d = X"00000001", "T-067 ENABLE after clear");
    check_counters("T-067 after clear");
    check_status('0', '0', "T-067");
    end_test(67);

    ------------------------------------------------ T-068: reset pending AXI
    begin_test(68, "reset aborts pending AXI B and R responses");
    -- IF-06: сброс прекращает незавершённые AXI-транзакции. Сначала держим
    -- принятую запись без BREADY, затем принятое чтение без RREADY.
    WAIT UNTIL falling_edge(clk);
    s_axi_awaddr <= X"10C"; s_axi_awprot <= "000"; s_axi_awvalid <= '1';
    s_axi_wdata <= X"DEADBEEF"; s_axi_wstrb <= "1111"; s_axi_wvalid <= '1';
    s_axi_bready <= '0'; s_axi_rready <= '0';
    raw_aw_done := FALSE; raw_w_done := FALSE; raw_b_seen := FALSE;
    raw_r_seen := FALSE;
    cyc := 0;
    WHILE NOT (raw_aw_done AND raw_w_done) AND cyc <= C_TIMEOUT LOOP
      WAIT UNTIL rising_edge(clk);
      IF s_axi_awvalid = '1' AND s_axi_awready = '1' THEN
        raw_aw_done := TRUE; s_axi_awvalid <= '0';
      END IF;
      IF s_axi_wvalid = '1' AND s_axi_wready = '1' THEN
        raw_w_done := TRUE; s_axi_wvalid <= '0';
      END IF;
      cyc := cyc + 1;
      WAIT UNTIL falling_edge(clk);
    END LOOP;
    s_axi_awvalid <= '0'; s_axi_wvalid <= '0';
    IF NOT (raw_aw_done AND raw_w_done) THEN
      fail("T-068 AW/W not accepted");
      do_reset;
    END IF;

    IF NOT abort_test THEN
      cyc := 0;
      WHILE NOT raw_b_seen AND cyc <= C_TIMEOUT LOOP
        WAIT UNTIL rising_edge(clk);
        IF s_axi_bvalid = '1' THEN raw_b_seen := TRUE; END IF;
        cyc := cyc + 1;
        WAIT UNTIL falling_edge(clk);
      END LOOP;
      check(raw_b_seen, "T-068 BVALID not asserted before reset");
      IF raw_b_seen THEN
        WAIT UNTIL falling_edge(clk);
        rst_n <= '0';
        FOR i IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
        check(s_axi_bvalid = '0', "T-068 BVALID survived reset");
        WAIT UNTIL falling_edge(clk);
        rst_n <= '1';
        FOR i IN 1 TO 10 LOOP
          WAIT UNTIL rising_edge(clk);
          check(s_axi_bvalid = '0', "T-068 BVALID after reset");
        END LOOP;
        s_axi_bready <= '0';
      END IF;
    END IF;
    do_reset;

    IF NOT abort_test THEN
      axi_rd(X"10C", d);
      check(d = X"00000000", "T-068 ACTION(0) cleared by reset");
    END IF;
    axi_rd_start(X"00C", "000");
    IF NOT abort_test THEN
      cyc := 0;
      WHILE NOT raw_r_seen AND cyc <= C_TIMEOUT LOOP
        WAIT UNTIL rising_edge(clk);
        IF s_axi_rvalid = '1' THEN raw_r_seen := TRUE; END IF;
        cyc := cyc + 1;
        WAIT UNTIL falling_edge(clk);
      END LOOP;
      check(raw_r_seen, "T-068 RVALID not asserted before reset");
      IF raw_r_seen THEN
        check(s_axi_rdata = X"00010000", "T-068 VERSION before reset");
        WAIT UNTIL falling_edge(clk);
        rst_n <= '0';
        FOR i IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
        check(s_axi_rvalid = '0', "T-068 RVALID survived reset");
        WAIT UNTIL falling_edge(clk);
        rst_n <= '1';
        FOR i IN 1 TO 10 LOOP
          WAIT UNTIL rising_edge(clk);
          check(s_axi_rvalid = '0', "T-068 RVALID after reset");
        END LOOP;
        s_axi_rready <= '0';
      END IF;
    END IF;
    do_reset;
    IF NOT abort_test THEN
      axi_rd(X"00C", d);
      check(d = X"00010000", "T-068 VERSION after reset");
      check_status('0', '0', "T-068");
    END IF;
    end_test(68);

    ------------------------------------------------ T-069: KEEP hole in payload
    begin_test(69, "KEEP hole in payload is preserved, positions not compacted");
    -- IF-02: KEEP=0 исключает байт, но не сдвигает последующие байты.
    -- Байт 50 (payload 0xAA) гасим, байт 51 (0xBB) должен остаться на месте.
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    commit_enable;
    mk_words(C_VLAN1_IHL6, C_VLAN1_IHL6'LENGTH, X"0000", FALSE, pkt, pn);
    pkt(3).data(111 DOWNTO 104) := X"00";
    pkt(3).keep(13) := '0';
    run_packet(pkt, pn);
    wait_service;
    check_counters("T-069");
    check_status('0', '0', "T-069");
    end_test(69);

    ------------------------------------------------ T-070: overflow after TLAST
    begin_test(70, "overflow event is not issued before TLAST");
    -- PC-08: после 128 слов без TLAST событие ещё не выдаётся; остаток
    -- принимается до TLAST, затем выдаётся ровно одно overflow-событие.
    set_rule(0, X"0800", X"FFFF", X"11", X"FF", X"12B7", X"FFFF", X"80000002");
    cfg_default(X"00000001");                 -- route 1, class 0
    FOR i IN big130'RANGE LOOP big130(i) := X"00"; END LOOP;
    FOR i IN C_VLAN1'RANGE LOOP big130(i) := C_VLAN1(i); END LOOP;
    mk_words(big130, 2064, X"0000", FALSE, pkt, pn);  -- 129 слов
    prepare_packet(pkt, pn);                   -- ожидается overflow-событие
    axis_send_range(pkt, 128, 0, 0, 0, 0);     -- первые 128 слов, без TLAST
    check_no_output(20, "T-070 before TLAST");
    IF NOT test_failed THEN
      axi_rd(X"004", d);
      check(d(0) = '1', "T-070 BUSY dropped before TLAST");
    END IF;
    IF NOT test_failed THEN
      axis_send_from(pkt, pn, 128);            -- 129-е слово с TLAST
      wait_service;
      check_counters("T-070");
      check_status('0', '1', "T-070 overflow after TLAST");
    ELSE
      do_reset;
    END IF;
    end_test(70);

    ------------------------------------------------------------------ итог
    FOR i IN 1 TO 5 LOOP WAIT UNTIL rising_edge(clk); END LOOP;
    REPORT "============================================================";
    IF axi_aw_cnt /= axi_b_cnt OR axi_w_cnt /= axi_b_cnt OR
       axi_ar_cnt /= axi_r_cnt THEN
      REPORT "FAIL final: AXI counts AW=" & INTEGER'IMAGE(axi_aw_cnt) &
             " W=" & INTEGER'IMAGE(axi_w_cnt) &
             " B=" & INTEGER'IMAGE(axi_b_cnt) &
             " AR=" & INTEGER'IMAGE(axi_ar_cnt) &
             " R=" & INTEGER'IMAGE(axi_r_cnt) SEVERITY WARNING;
      v_err := v_err + 1;
    END IF;

    pass_cnt := 0; fail_cnt := 0;
    FOR i IN 1 TO C_LAST_TEST LOOP
      IF test_done(i) THEN
        IF test_pass(i) THEN
          pass_cnt := pass_cnt + 1;
        ELSE
          fail_cnt := fail_cnt + 1;
        END IF;
      ELSE
        fail_cnt := fail_cnt + 1;
        REPORT "FAIL " & tid(i) & ": not executed" SEVERITY WARNING;
      END IF;
    END LOOP;

    REPORT "TOTAL TESTS: " & INTEGER'IMAGE(pass_cnt) & " PASS, " &
           INTEGER'IMAGE(fail_cnt) & " FAIL";
    REPORT "ERROR COUNTERS: seq=" & INTEGER'IMAGE(v_err) &
           ", mon=" & INTEGER'IMAGE(err_mon) &
           ", proto=" & INTEGER'IMAGE(err_proto) &
           ", idle=" & INTEGER'IMAGE(err_idle);
    FOR i IN 1 TO C_LAST_TEST LOOP
      IF test_done(i) AND NOT test_pass(i) THEN
        REPORT "FAILED TEST: " & tid(i) SEVERITY WARNING;
      END IF;
    END LOOP;

    sim_done <= '1';
    WAIT FOR 100 ns;
    IF fail_cnt = 0 AND v_err = 0 AND err_mon = 0 AND
       err_proto = 0 AND err_idle = 0 THEN
      REPORT "ALL TESTS PASSED" SEVERITY NOTE;
    ELSE
      REPORT "TESTS FAILED" SEVERITY ERROR;
    END IF;
    WAIT;
  END PROCESS;

END ARCHITECTURE sim;
