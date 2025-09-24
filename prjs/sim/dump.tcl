global env

fsdbDumpfile "$env(TB_TOP_MODULE).fsdb"
fsdbDumpvars 0 "$env(TB_TOP_MODULE)"

run