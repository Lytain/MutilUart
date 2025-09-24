.PHONY: anvlog elab simv wave clean

# define params
# test case
TC0 ?= vlearn
# test module
TC1 ?= 033_uart_monitor
TM  ?= $(shell echo "$(TC1)" | awk '{print substr($$0,5)}')
# filelist path
PH  ?= /home/${USER}/LY25ASIC/01RTL/${TC0}/${TC1}/filelist/
# module file list
FL  ?= uart_monitor
# output logs
OLOGS  ?= /home/${USER}/LY25ASIC/01RTL/${TC0}/${TC1}/sim/logs/
OWAVES ?= /home/${USER}/LY25ASIC/01RTL/${TC0}/${TC1}/sim/waves/
OUTPUT ?= simv

export TB_TOP_MODULE = tb_${TM}
VPD_FILE   = ${TB_TOP_MODULE}.vpd
FSDB_FILE  = ${TB_TOP_MODULE}.fsdb
ALL_DEFINE = +define+VIRAGE_FAST_VERILOG +define+DISPLAY

# compile cmd
CM = -cm line+cond+fsm+branch+tgl
CM_NAME = -cm_name ${OUTPUT}
CM_DIR  = -cm_dir ./${OUTPUT}.vdb

ANVLG = vlogan -full64 -sverilog -nc +v2k -kdb -work WORK ${ALL_DEFINE} -f ${PH}${FL}.f

# vcs
ELAB = vcs ${TB_TOP_MODULE}                              \
      -LDFLAGS -Wl,--no-as-needed                        \
	  ${CM}                                              \
	  ${CM_NAME}                                         \
	  ${CM_DIR}                                          \
	  -full64 -R -debug_pp                              \
	  -timescale=1ns/1fs                                 \
	  -o ${OUTPUT}                                       \
	  -lca -kdb                                          \
	  -P ${VERDI_HOME}/share/PLI/VCS/LINUX64/novas.tab   \
	  ${VERDI_HOME}/share/PLI/VCS/LINUX64/pli.a          \
	  -l ${OLOGS}e_${TM}.log

# simv
SIMV = ./${OUTPUT}                                       \
	-ucli -i dump.tcl                                    \
	+fsdb+glitch=0                                       \
	+fsdb+autoflush                                      \
	-l ${OLOGS}s_${TM}.log

WAVE_DVE = dve -vpd ${VPD_FILE} &

MV_FSDB  = mv ./${FSDB_FILE} ${OWAVES}${FSDB_FILE}

# verdi
WAVE_VERDI = verdi -preTitle ${TB_TOP_MODULE} -sverilog -simflow -lib work -top ${TB_TOP_MODULE} -ssf ${OWAVES}${FSDB_FILE} -f ${PH}${FL}.f -l ${OWAVES}v_${TM}.log &

WAVE_VERDI_SSWR = verdi -preTitle ${TB_TOP_MODULE} -sverilog -simflow -lib work -top ${TB_TOP_MODULE} -ssf ${OWAVES}${FSDB_FILE} -sswr ${OWAVES}signals/${TC0}/${TB_TOP_MODULE}.rc -f ${PH}${FL}.f -l ${OWAVES}v_${TM}.log &

# coverage urg
REPORT_CM = urg -dir ./${OUTPUT}.vdb -format both -report ./report/cm_report

################################################################
anvlog:
	${ANVLG}

# vcs
elab:
	${ELAB}

# simv
simv:
	${SIMV}
	mkdir -p ${OWAVES}
	${MV_FSDB}

# dve 
wave_dve:
	${WAVE_DVE}

# verdi
wave_verdi:
ifeq (, $(wildcard ${OWAVES}/${TB_TOP_MODULE}.rc))
	${WAVE_VERDI}
else
	${WAVE_VERDI_SSWR}
endif

# coverage
report_cm:
	${REPORT_CM}

print-%  : ; @echo $* = $($*)

clean:
	rm -rf csrc logs/* waves/* verdi verdiLog
	rm -rf DVEfiles simv* *.vpd *.key *.log *.vpd novas* *.fsdb verdiLog work* \
	cm_report*
	find ./work -type f -exec rm -f {} \;
