# Запуск TB с netlist в Vivado GUI

Практическая инструкция · Windows / Linux 

## 1. Что должно быть в папке

Распакуйте весь комплект в рабочую папку по выбору. Сохраните структуру каталогов. 

| Файл / папка | Назначение |
| --- | --- |
| `lab_config.tcl` | Выбор модуля, netlist, FPGA part, длительности первого прогона |
| `Makefile` | Команды создания проекта и запуска GUI |
| `scripts/create_project.tcl` | Создание нового проекта и настройка XSim |
| `scripts/waves.tcl` | Группы сигналов и запись диаграмм |
| `tb/` | Два минимальных TB; используется только TB своего модуля |
| `netlist/classifier/` | Место для netlist Classifier |
| `netlist/integrity/` | Место для netlist Integrity |
| `specs/`, `templates/` | ТЗ и формы тест-плана / bug report |

**Classifier:** файл TB — `tb_axis_packet_classifier.vhd`, верхняя entity TB — `tb_axis_packet_classifier`. Адрес AXI4-Lite имеет 12 бит.

**Integrity:** файл TB — `tb_axis_integrity_engine.vhd`, верхняя entity TB — `tb_axis_integrity_engine`. Адрес AXI4-Lite имеет 8 бит.

В обоих шаблонах экземпляр `dut : entity work.dut_dcp` уже соединён со всеми сигналами TB через именованный `port map`. Имя файла netlist может отличаться от имени entity. Ожидается верхняя entity `dut_dcp` с портами из ТЗ; если преподаватель переименовал её, замените только имя entity в строке экземпляра TB. Generics не передаются: параметры netlist зафиксированы.

В одном проекте используйте один netlist одного варианта и один главный TB. Два файла с entity `dut_dcp` нельзя одновременно компилировать в одну библиотеку.

## 2. Подготовка Vivado

Установите Vivado и поддержкой семейства FPGA Artix 7. FPGA-плата для симуляции не нужна.

Скрипты рассчитаны на публичные команды и свойства Vivado 2021.x–2026.x. Настройка `xsim.simulate.custom_tcl` описана и в [UG900 для 2021.1](https://docs.amd.com/r/2021.1-English/ug900-vivado-logic-simulation/Vivado-Simulator-Simulation-Options), в [UG900 для 2026.1](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Vivado-Simulator-Simulation-Options) и в других аналогичных руководствах. Она позволяет настроить waveforms до первого продвижения времени.

Совместимость команд не гарантирует совместимость netlist с любой версией библиотек. Желательно использовать версию Vivado 2025.1, на которой были собраны netlist. Netlist из новой версии может не загрузиться в старой. В этом случае запросите совместимый netlist. Не переносите `.xpr` между версиями; создайте проект заново из исходных файлов комплекта.

В данном комплекте проверены VHDL шаблоны и их соединение с интерфейсами, а также логика Makefile/Tcl на версии 2025.1. Запуск в настоящем Vivado  на всех версиях 2021–2026 не выполнялся.

Для запуска через Makefile нужны GNU Make и Bash. В Windows подойдет Git Bash с установленным GNU Make. Если доступен только `mingw32-make`, используйте это имя вместо `make`, оставив Bash в PATH. Можно запустить тот же Tcl напрямую из Vivado GUI без Make.

## 3. Автоматический запуск

### 3.1. Укажите свой модуль и netlist

Для Classifier положите файл как `netlist/classifier/dut_funcsim.vhd`; для Integrity — как `netlist/integrity/dut_funcsim.vhd`. Откройте `lab_config.tcl` и выберите модуль:

```tcl
set cfg(module) classifier
# Для другого модуля: set cfg(module) integrity
set cfg(netlist) {}
set cfg(part) {}
set cfg(runtime) 1us
```

Пустой `cfg(netlist)` означает стандартный путь для выбранного модуля. При другом имени укажите относительный путь от корня комплекта или абсолютный путь. В Tcl пути с пробелами заключайте в фигурные скобки, в Windows используйте `/`:

```tcl
set cfg(netlist) {netlist/variant 01/my_model.vhd}
```

Пустой `cfg(part)` включает поиск поля `Device : ...` в заголовке netlist. Если его нет, впишите точный FPGA part из данных преподавателя. Значение ниже — только пример:

```tcl
set cfg(part) xc7a200tsbg484-1
```

Скрипт проверяет наличие part в установленной Vivado и соответствие заголовку netlist. Остальные параметры можно оставить как в комплекте.

### 3.2. Запуск в Linux

Откройте Bash, подключите окружение своей установки Vivado и перейдите в папку комплекта. Замените пути на существующие:

```bash
source /tools/Xilinx/2025.1/Vivado/settings64.sh
cd ${ROOT_DIR}
make gui
```

Если путь уже настроен, команду `source` повторять не нужно. Альтернатива — указать исполняемый файл явно:

```bash
make gui VIVADO=/tools/Xilinx/2025.1/Vivado/bin/vivado
```

или прописать source в .bashcr

### 3.3. Запуск в Windows

Откройте Bash с доступным GNU Make, перейдите в распакованную папку и задайте путь к `vivado.bat`. Для установки из предыдущих примеров:

```bash
cd /c/${ROOT_DIR}
make gui VIVADO=C:/Xilinx/2025.1/Vivado/bin/vivado.bat
```

Если в пути есть пробелы, заключите весь аргумент в кавычки:

```bash
make gui "VIVADO=C:/EDA Tools/Vivado/2025.1/bin/vivado.bat"
```

В аргументах `NETLIST` и в `lab_config.tcl` задавайте абсолютные Windows-пути как `C:/...`. Формат `/c/...` используйте для `cd` в Bash. Makefile отключает автоматическое преобразование аргументов MSYS при вызове нативной Vivado.

### 3.4. Команды и результат запуска

Параметры Make переопределяют `lab_config.tcl` только для данного запуска:

```bash
make gui MODULE=integrity RUNTIME=2us
make gui MODULE=classifier NETLIST=netlist/variant01.vhd
make project MODULE=classifier
make help
```

`make gui` создаёт новый `.xpr`, компилирует netlist и TB, выполняет elaboration, открывает симуляцию и запускает её на заданное время. `make project` создаёт проект без симуляции; затем откройте напечатанный `.xpr` через File → Open Project и выберите Run Behavioral Simulation.

Каждый запуск создаёт каталог `build/<версия>/<модуль>/<идентификатор>/`. Точный путь выводится строкой `PROJECT:`. Там находятся проект, `run_info.txt`, сценарий `simulate.tcl` и, после первого запуска симуляции, `interfaces.wcfg`. Исходный TB остаётся в `tb/`: проект ссылается на этот файл. Netlist также подключается по исходному пути.

Сначала появятся группы CLOCK_RESET, AXI4_LITE с подгруппами AW/W/B/AR/R, S_AXIS и выходные потоки. У Classifier это M_AXIS_0…M_AXIS_3 и M_AXIS_EVENT, у Integrity — M_AXIS и M_AXIS_RESULT. DATA/адреса/маски показаны в hex, VALID/READY/LAST и clock/reset — в bin.

В исходном TB период clock равен 10 нс; `rst_n` становится 1 на спаде в 210 нс. Все остальные входы DUT заданы нулём, включая READY приёмников. После сброса нет транзакций и модуль остаётся выключенным. Это ожидаемое поведение шаблона. Позже собственный TB должен настраивать ENABLE и управлять приёмниками.

**Используйте Run For с конечным интервалом, например 1 us.** Кнопка Run All для исходного шаблона будет работать бесконечно, потому что clock не останавливается. Остановить текущий расчёт можно кнопкой Pause/Break. Рекомендуется отдельно продумывать систему с watchdog таймерами, которые останавливают генератор clock в TB.

### 3.5. Тот же автоматический запуск из открытого Vivado

Откройте пустую сессию Vivado. Если есть другой проект, сначала сохраните и закройте его. Настройте `lab_config.tcl`, затем в Tcl Console выполните:

```tcl
set axis_lab_args {}
source {${ROOT_DIR}/scripts/create_project.tcl}
```

Для Linux замените путь. Параметры можно передать непосредственно:

```tcl
set axis_lab_args {-module integrity -action gui -runtime 2us}
source {${ROOT_DIR}/scripts/create_project.tcl}
```

Скрипт создаст проект и запустит симуляцию так же, как Makefile. Для автоматического запуска из командной строки Vivado без Make предусмотрен эквивалент; в Windows Command Prompt используйте `vivado.bat` из нужной установки:

```text
vivado -mode gui -source scripts/create_project.tcl
```

Команду выполняют из корня комплекта. Дополнительные параметры идут после `-tclargs`, например `-tclargs -module integrity -action gui`.

## 4. Полностью ручной запуск через GUI

Эта последовательность действий позволит создать проект и запустить симуляцию. Названия меню могут немного отличаться между выпусками Vivado.

### 4.1. Создайте проект и добавьте файлы

1. Выберите Create Project. Задайте отдельную папку проекта, например `manual_classifier_2025_1`.
2. Выберите RTL Project и Do not specify sources at this time. На странице Default Part укажите xc7a200tsbg484-1. Завершите.
3. Выберите Add Sources → Add or Create Simulation Sources → Add Files. Добавьте только выданный функциональный `.vhd` netlist и TB своего модуля из `tb/`.
4. Чтобы редактировать TB в папке комплекта, снимите Copy sources into project. Если оставили копирование, редактируйте именно копию, которую показывает Sources.
5. В Sources → Simulation Sources выберите главный TB и нажмите Set as Top. Netlist должен оказаться под экземпляром `dut`; верхом симуляции является TB.
6. Для обоих файлов проверьте File Type и одну библиотеку, например `xil_defaultlib`. В HDL имя `work` означает текущую библиотеку компиляции, поэтому имеющийся `entity work.dut_dcp` связывается корректно. Пакеты собственного TB добавляются туда же и должны предшествовать использующим их файлам.

Не добавляйте второй вариант и второй главный TB. В GUI выбирается **Run Behavioral Simulation**. Обзор режимов: [AMD UG900: Running Functional Simulation](https://docs.amd.com/r/2025.1-English/ug900-vivado-logic-simulation/Running-Functional-Simulation).

### 4.2. Настройте XSim

Откройте Settings → Simulation:

- Target simulator: Vivado Simulator / XSim; Simulator language: Mixed.
- Elaboration: Debug level = typical. В дополнительные параметры xelab внесите `-L unisim -L unimacro -L secureip`.
- Simulation: Run time = `0ns`, Custom Tcl оставьте пустым. Это позволит добавить сигналы до прогона. Глобальное логирование всех внутренних сигналов netlist не требуется.

Для XSim используются библиотеки установленной Vivado. Если не найдены `unisim` или конкретный примитив, проверьте выбранную установку, семейство устройства и версию экспорта; `compile_simlib` для стороннего симулятора к этому маршруту не относится.

Нажмите Run Simulation → Run Behavioral Simulation. Дождитесь появления Scope, Objects и Wave. Ошибка компиляции или elaboration — повод сначала исправить комплект/настройки.

### 4.3. Настройте waveforms

Вариант с готовыми группами: после загрузки симуляции выполните в Tcl Console две команды. Для Integrity замените `classifier` на `integrity`:

```tcl
source {${ROOT_DIR}/scripts/waves.tcl}
axis_lab_waves::setup classifier {${CUSTOM_PATH}/manual_interfaces.wcfg}
```

Имя `.wcfg` должно быть отдельным для каждого модуля и TB. Скрипт при первом вызове создаёт группы, при повторном открывает сохранённую конфигурацию. Затем задайте Run For = 1 us и нажмите Run For.

Полностью вручную: в Scope выберите область TB; в Objects выделите сигналы одного интерфейса и выполните Add to Wave Window. В Wave выделите добавленные строки и выберите New Group / Group из контекстного меню. Повторите для следующего интерфейса. Точные наборы:

| Группа | Сигналы TB |
| --- | --- |
| CLOCK_RESET | `clk`, `rst_n` |
| AXI4_LITE / AW | `s_axi_awvalid`, `s_axi_awready`, `s_axi_awaddr`, `s_axi_awprot` |
| AXI4_LITE / W | `s_axi_wvalid`, `s_axi_wready`, `s_axi_wdata`, `s_axi_wstrb` |
| AXI4_LITE / B | `s_axi_bvalid`, `s_axi_bready`, `s_axi_bresp` |
| AXI4_LITE / AR | `s_axi_arvalid`, `s_axi_arready`, `s_axi_araddr`, `s_axi_arprot` |
| AXI4_LITE / R | `s_axi_rvalid`, `s_axi_rready`, `s_axi_rdata`, `s_axi_rresp` |
| S_AXIS и каждый data-выход | Все `tvalid`, `tready`, `tdata`, `tkeep`, `tuser`, `tlast` с префиксом этого потока |
| EVENT или RESULT | Все `tvalid`, `tready`, `tdata`, `tkeep`, `tlast`; TUSER у этих интерфейсов нет |

Подгруппы AW/W/B/AR/R можно поместить в общую AXI4_LITE. Через Radix задайте Hexadecimal для шин и Binary для управляющих сигналов. Добавляйте сигналы до прогона. Если добавили позже и история отсутствует, выполните Restart и повторите конечный интервал. Сохраните Wave Configuration As в отдельный `.wcfg`. Группы описаны в [AMD UG900: Grouping Signals and Objects](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation/Grouping-Signals-and-Objects), команды — в [UG835: add_wave_group](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands/add_wave_group) и [add_wave](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands/add_wave).

## 5. Разработка и повторный запуск TB

Дополняйте TB своего модуля по тест-плану. У каждого входа DUT должен быть один владелец: не добавляйте второй процесс, который одновременно управляет сигналом первого. Драйверы удобно изменяют стимулы на спаде, мониторы учитывают handshake на нарастающем фронте; значения после обновления последовательной логики наблюдаются с учётом delta cycles. Прогуглиглите все что не поняли из этого и последующего абзаца.

Первый собственный сценарий начинается после снятия reset. Приёмники должны выдавать READY; затем настройте регистры через AXI4-Lite и включите тракт по ТЗ. Для приёма всех данных и служебных сообщений нужны независимые sinks. Предусмотрите независимый расчёт ожидаемого результата, сравнение, журнал Test ID, контроль лишних/пропавших передач и ограничение ожиданий.

После изменения VHDL сохраните файл и выберите **Relaunch Simulation**, чтобы заново скомпилировать TB. Обычный Restart обнуляет время уже скомпилированного снимка и не учитывает изменения исходника. Автоматически созданный проект при Relaunch снова выполняет свой `simulate.tcl`, открывает сохранённый `interfaces.wcfg` и проходит заданный интервал.

Изменение `lab_config.tcl` влияет на следующий запуск создания проекта, но не переписывает уже созданный проект. Для большего интервала используйте Run For или создайте новый проект с `RUNTIME`. Новые пакеты/вспомогательные VHDL-файлы перечислите в `cfg(extra_tb)` перед главным TB либо добавьте вручную через Add Simulation Sources.

Сохраните изменения групп через Save Wave Configuration перед Relaunch. Дополнительные сигналы уровня TB, например Test ID, можно добавить в Wave вручную. При автоматическом запуске сигналы уровня TB логируются без рекурсивного обхода внутреннего netlist.

Чтобы готовый VHDL стенд мог завершать Run All, добавьте собственный признак окончания и остановку генератора clock, завершите watchdog и остальные процессы, планирующие будущие события. Перед этим проверьте отсутствие незавершённых ожиданий и выведите итог общего прогона.

## 6. Диаграммы и сдаваемые файлы

На скриншоте покажите контекст и первый нарушенный момент: clock/reset, Test ID либо настройки, VALID/READY и нужные поля. Используйте курсоры и читаемый масштаб. Для AXIS учитывается нарастающий фронт с VALID=READY=1; нарушение удержания слова исследуют на всём интервале ожидания READY. Поясните под изображением ожидание, факт и ссылку на ТЗ.

`.wcfg` хранит список групп/сигналов и оформление; `.wdb` хранит рассчитанную историю. Для воспроизведения диаграмм нужны оба файла. Каталог XSim обычно находится внутри проекта в `<имя>.sim/sim_1/behav/xsim/`; точный путь смотрите в Tcl Console и журналах запуска. После окончания прогона и закрытия симуляции сохраните `.wdb`, `.wcfg`, журнал XSim и использованные TB/стимулы в папку отчёта, чтобы Relaunch не заменил результаты. Дополнительно сохраните PNG со своими пояснениями.

## 7. Если запуск не получился

| Наблюдение | Что проверить |
| --- | --- |
| `make` / `bash` / `vivado` не найдены | Наличие программы и PATH; задайте `VIVADO` явно либо запустите Tcl из Vivado GUI |
| Missing netlist / Device not found | Путь к выданному файлу, выбранный модуль, поле Device или явный `cfg(part)` |
| Part unknown / uninstalled | Точный FPGA part и установленное семейство устройств |
| Entity `dut_dcp` не найдена | Верхнюю entity netlist, одинаковость выбранной библиотеки, порядок компиляции |
| Порты / разрядности не совпадают | Соответствие netlist выбранному TB; 12-битный адрес у Classifier, 8-битный у Integrity |
| Дублирование entity | Только один вариант DUT и один главный TB в проекте |
| Unisim / primitive не найдены | Версию Vivado, библиотеки XSim этой установки и совместимость экспорта |
| Wave signal not found | Правильную верхнюю entity TB и запуск simulation до вызова `waves.tcl` |
| Нет транзакций, clock работает | Исходный шаблон генерирует только clock/reset; тесты, READY и настройку ENABLE добавляет студент |
| Run All не возвращает управление | Нажмите Pause/Break; используйте конечный Run For до реализации завершения TB |
| В Wave нет прошлого участка | Сигнал был добавлен после расчёта; Restart и повторный прогон с заранее добавленными сигналами |

Если ошибка связана с отсутствующим свойством или изменением GUI конкретной версии, воспользуйтесь ручным маршрутом и сохраните полный текст сообщения вместе с `version -short`. Основной справочник по симуляции — [AMD UG900](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation); справочник команд — [AMD UG835](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands).
