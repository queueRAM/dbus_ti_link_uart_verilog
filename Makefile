##############################################################
# Board and speed selection
##############################################################
board = icestick
include boards/$(board)/Makefile
#board dbus speed. If commented, it is up to the board Makefile.
#safe default for bad cables / slower calcs.
dbusMHz = 2

##############################################################
# Overrides
##############################################################
#override uart rate.
# uartrate = 57600
#disable hwflow by uncommenting to undefine, overriding board Makefile.
# undefine hwflow
#override buffer sizes if desired
# uartrxbufpow2 = 9
# uarttxbufpow2 = 9

##############################################################
# Flags
##############################################################
iverilog_flags = -g2005 -Wall
icetime_flags = -d $(chip) -P $(package)
synth_macros = -D$(board)=board -Duartrate=$(uartrate) -Dclock=$(MHz)000000 -Duartrxbufpow2=$(uartrxbufpow2) -Duarttxbufpow2=$(uarttxbufpow2)
ifeq ($(synth),ice40)
nextpnr_target = --$(chip) --package $(package)
yosys_synthflags = -blif main.blif -abc2
nextpnr_flags = --pcf $(pcf) #-r
pack = icepack
pack_flags = $< $@
else ifeq ($(synth),gowin)
nextpnr_target = --device $(device) --vopt family=$(family)
nextpnr_flags = --vopt cst=$(cst)
pack = gowin_pack
pack_flags = -d $(family) -o main.fs main.pnr.json
endif

##############################################################
# Defines
##############################################################
ifdef dbusMHz
synth_macros += -Ddbusclock=$(dbusMHz)000000
endif
ifdef uartmirror
synth_macros += -Duartmirror=y
endif
ifdef hwflow
synth_macros += -Dhwflow=y
endif
ifdef invleds
synth_macros += -Dinvleds=y
endif
##############################################################

.PHONY: all
all: banner main.iv main.json main.txt main.bin

.PHONY: banner
banner:
	@echo "***** dbus_ti_link_uart_verilog"
	@echo "***** Roc Vallès i Domènech"
	@echo "board: $(board)"
	@echo "UART rate: $(uartrate)"
ifdef hwflow
	@echo "UART flow control: RTS/CTS enabled."
else
	@echo "UART flow control: Disabled."
endif

main.iv: main.v uart.v clock.v ram.v dbus.v
	@echo "***** Synthetising with iverilog as sanity check..."
	iverilog $(synth_macros) $(iverilog_flags) -s main -o main.iv main.v

main.json: main.v uart.v clock.v ram.v dbus.v
	@echo "***** Synthetising..."
	yosys $(synth_macros) -q -l yosys.log -p "synth_$(synth) -top main -json main.json $(yosys_synthflags)" main.v

main.txt: main.json $(pcf)
	@echo "***** Placing and Routing..."
	nextpnr-$(pnr) --top main --json main.json --freq $(MHz) --quiet --log nextpnr.log $(nextpnr_target) $(nextpnr_flags) --write main.pnr.json

icetime.json: main.txt $(pcf)
	@echo "***** Timing analysis..."
	icetime -c $(MHz) -j icetime.json $(icetime_flags) main.txt

main.bin: main.txt
	@echo "***** Packing..."
	$(pack) $(pack_flags)

.PHONY: clean
clean:
	@echo "***** Removing build artifacts..."
	rm -f main.iv main.blif main.json main.txt main.bin icetime.json yosys.log nextpnr.log main.pnr.json main.fs

.PHONY: prog
prog: main.bin
	@echo "***** Programming..."
ifeq ($(programmer),iceprog)
	iceprog main.bin
endif
ifeq ($(programmer),tinyprog)
	tinyprog --pyserial -p main.bin
endif
ifeq ($(programmer),icesprog)
	icesprog -w main.bin
endif
ifeq ($(programmer),icecore)
	stty -F /dev/ttyACM0 raw
	cat main.bin >/dev/ttyACM0
endif
ifeq ($(programmer),dfu-util)
	dfu-util --alt 0 --reset --download main.bin
endif
ifeq ($(programmer),openfpgaloader)
	openFPGALoader -b $(board) -f main.fs
endif

.PHONY: warmboot
warmboot:
	@echo "***** Warm boot..."
ifeq ($(programmer),iceprog)
	iceprog -t
endif
ifeq ($(programmer),tinyprog)
	tinyprog -b
endif
ifeq ($(programmer),icesprog)
	icesprog -p
endif
