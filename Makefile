# Build with the macOS KLIC port.  Override KLIC=... if installed elsewhere.
KLIC ?= klic
BUILD_DIR ?= build
OMP_ROOT ?= ../omp-kl1
STRICT = "$(CURDIR)/tools/klic-strict.sh" "$(KLIC)"
COMMON = term.kl1 subst.kl1
PROLOG = prolog.kl1 prolog_db.kl1 prolog_table.kl1 datalog.kl1 chr.kl1 chr_logic.kl1

.PHONY: all test diagnostics test-omp clean
all: $(BUILD_DIR)/prolog $(BUILD_DIR)/datalog $(BUILD_DIR)/egglog $(BUILD_DIR)/kmlc $(BUILD_DIR)/prologc $(BUILD_DIR)/metamath $(BUILD_DIR)/mm0-check $(BUILD_DIR)/opentheory-read $(BUILD_DIR)/opentheory-check $(BUILD_DIR)/lprolog

# KLIC drops .c/.ext/.db files next to the sources it compiles, so build in a
# separate scratch copy for each executable.
$(BUILD_DIR)/prolog: $(addprefix src/,$(COMMON) $(PROLOG) prolog_static.kl1 plmain.kl1) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/" && cd "$(BUILD_DIR)" && \
	  $(STRICT) -o prolog $(COMMON) $(PROLOG) prolog_static.kl1 plmain.kl1

$(BUILD_DIR)/datalog: $(addprefix src/,$(COMMON) datalog.kl1 dlmain.kl1) tools/klic-strict.sh Makefile
	mkdir -p $(BUILD_DIR)/dl && cp $(filter %.kl1,$^) $(BUILD_DIR)/dl/ && cd $(BUILD_DIR)/dl && \
	  $(STRICT) -o ../datalog $(COMMON) datalog.kl1 dlmain.kl1

$(BUILD_DIR)/egglog: $(addprefix src/,$(COMMON) egraph.kl1 eggmain.kl1) tools/klic-strict.sh Makefile
	mkdir -p $(BUILD_DIR)/egg && cp $(filter %.kl1,$^) $(BUILD_DIR)/egg/ && cd $(BUILD_DIR)/egg && \
	  $(STRICT) -o ../egglog $(COMMON) egraph.kl1 eggmain.kl1

test: all $(BUILD_DIR)/positive $(BUILD_DIR)/stratified $(BUILD_DIR)/aggregates $(BUILD_DIR)/bounded $(BUILD_DIR)/egg-tables $(BUILD_DIR)/egg-rewrite $(BUILD_DIR)/egg-upstream $(BUILD_DIR)/egg-schedule $(BUILD_DIR)/kml-eval $(BUILD_DIR)/kml-types $(BUILD_DIR)/kml-integer $(BUILD_DIR)/kml-table $(BUILD_DIR)/kml-lexer $(BUILD_DIR)/kml-lower $(BUILD_DIR)/chr-ground $(BUILD_DIR)/chr-logic $(BUILD_DIR)/prolog-chr $(BUILD_DIR)/chr-oracle $(BUILD_DIR)/provenance $(BUILD_DIR)/abduction $(BUILD_DIR)/ilp-bias $(BUILD_DIR)/ilp $(BUILD_DIR)/ilp-oracle $(BUILD_DIR)/metamath-replay $(BUILD_DIR)/mm0-binary $(BUILD_DIR)/pattern-unify $(BUILD_DIR)/lambda-prolog
	BUILD_DIR="$(abspath $(BUILD_DIR))" sh test/run.sh
	sh test/metamath-db.sh "$(abspath $(BUILD_DIR))/metamath"
	sh test/lprolog-source.sh "$(abspath $(BUILD_DIR))/lprolog"
	sh test/opentheory-read.sh "$(abspath $(BUILD_DIR))/opentheory-read"
	sh test/opentheory-check.sh "$(abspath $(BUILD_DIR))/opentheory-check"
	python3 test/mm0-db.py "$(abspath $(BUILD_DIR))/mm0-check"
	sh test/kml-compiled.sh "$(KLIC)" "$(abspath $(BUILD_DIR))/kmlc"
	sh test/prolog-compiled.sh "$(KLIC)" "$(abspath $(BUILD_DIR))/prologc" "$(abspath $(BUILD_DIR))/prolog"
	python3 test/ilp-oracle.py "$(abspath $(BUILD_DIR))/ilp-oracle"
	python3 test/chr-oracle.py "$(abspath $(BUILD_DIR))/chr-oracle"
	python3 test/pattern-unify-oracle.py "$(abspath $(BUILD_DIR))/pattern-unify"
	python3 test/kml-integer.py "$(abspath $(BUILD_DIR))/kml-integer"
	python3 test/kml-table.py "$(abspath $(BUILD_DIR))/kml-table"
	sh test/egg-upstream.sh "$(abspath $(BUILD_DIR))/egg-upstream"

diagnostics:
	sh test/diagnostics.sh "$(KLIC)"

test-omp:
	sh test/omp-rules.sh "$(OMP_ROOT)" "$(KLIC)"

clean:
	rm -rf "$(BUILD_DIR)"

$(BUILD_DIR)/positive: $(addprefix src/,$(COMMON) datalog.kl1 datalog_naive.kl1) test/positive.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/positive-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/positive-src/" && cd "$(BUILD_DIR)/positive-src" && \
	  $(STRICT) -o ../positive $(COMMON) datalog.kl1 datalog_naive.kl1 positive.kl1

$(BUILD_DIR)/stratified $(BUILD_DIR)/aggregates $(BUILD_DIR)/bounded: $(BUILD_DIR)/%: $(addprefix src/,$(COMMON) datalog.kl1) test/%.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/$*-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/$*-src/" && cd "$(BUILD_DIR)/$*-src" && \
	  $(STRICT) -o ../$* $(COMMON) datalog.kl1 $*.kl1

$(BUILD_DIR)/kml-eval: $(addprefix src/,$(COMMON) kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_eval.kl1) test/kml-eval.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kml" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kml/" && cd "$(BUILD_DIR)/kml" && \
	  $(STRICT) -o ../kml-eval $(COMMON) kml_integer.kl1 kml_string.kl1 kml_table.kl1 kml_eval.kl1 kml-eval.kl1

$(BUILD_DIR)/chr-ground: $(addprefix src/,$(COMMON) chr.kl1) test/chr-ground.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/chr" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/chr/" && cd "$(BUILD_DIR)/chr" && \
	  $(STRICT) -o ../chr-ground $(COMMON) chr.kl1 chr-ground.kl1

$(BUILD_DIR)/provenance: $(addprefix src/,$(COMMON) datalog.kl1 datalog_replay.kl1) test/provenance.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/proof" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/proof/" && cd "$(BUILD_DIR)/proof" && \
	  $(STRICT) -o ../provenance $(COMMON) datalog.kl1 datalog_replay.kl1 provenance.kl1

$(BUILD_DIR)/abduction: $(addprefix src/,$(COMMON) $(PROLOG) datalog_replay.kl1 abduction.kl1 abduction_goal.kl1) test/abduction-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/alp" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/alp/" && cd "$(BUILD_DIR)/alp" && \
	  $(STRICT) -o ../abduction $(COMMON) $(PROLOG) datalog_replay.kl1 abduction.kl1 abduction_goal.kl1 abduction-main.kl1

$(BUILD_DIR)/kml-lower: $(addprefix src/,$(COMMON) kml_string.kl1 kml_effect.kl1 kml_lower.kl1) test/kml-lower.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kml-lower-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kml-lower-src/" && cd "$(BUILD_DIR)/kml-lower-src" && \
	  $(STRICT) -o ../kml-lower $(COMMON) kml_string.kl1 kml_effect.kl1 kml_lower.kl1 kml-lower.kl1

$(BUILD_DIR)/kmlc: $(addprefix src/,$(COMMON) datalog.kl1 kml_integer.kl1 kml_string.kl1 kml_type.kl1 kml_coverage.kl1 kml_effect.kl1 kml_lower.kl1 kml_emit.kl1 kml_lex.kl1 kml_parse.kl1 kmlc_main.kl1) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kmlc-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kmlc-src/" && cd "$(BUILD_DIR)/kmlc-src" && \
	  $(STRICT) -o ../kmlc $(COMMON) datalog.kl1 kml_integer.kl1 kml_string.kl1 kml_type.kl1 kml_coverage.kl1 kml_effect.kl1 kml_lower.kl1 kml_emit.kl1 kml_lex.kl1 kml_parse.kl1 kmlc_main.kl1

$(BUILD_DIR)/ilp-bias: $(addprefix src/,$(COMMON) datalog.kl1 ilp_bias.kl1) test/ilp-bias.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/ilp-bias-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/ilp-bias-src/" && cd "$(BUILD_DIR)/ilp-bias-src" && \
	  $(STRICT) -o ../ilp-bias $(COMMON) datalog.kl1 ilp_bias.kl1 ilp-bias.kl1

$(BUILD_DIR)/ilp: $(addprefix src/,$(COMMON) datalog.kl1 datalog_naive.kl1 ilp_bias.kl1 ilp.kl1 ilp_verify.kl1) test/ilp-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/ilp-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/ilp-src/" && cd "$(BUILD_DIR)/ilp-src" && \
	  $(STRICT) -o ../ilp $(COMMON) datalog.kl1 datalog_naive.kl1 ilp_bias.kl1 ilp.kl1 ilp_verify.kl1 ilp-main.kl1

$(BUILD_DIR)/ilp-oracle: $(addprefix src/,$(COMMON) datalog.kl1 ilp_bias.kl1 ilp.kl1) test/ilp-oracle-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/ilp-oracle-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/ilp-oracle-src/" && cd "$(BUILD_DIR)/ilp-oracle-src" && \
	  $(STRICT) -o ../ilp-oracle $(COMMON) datalog.kl1 ilp_bias.kl1 ilp.kl1 ilp-oracle-main.kl1

$(BUILD_DIR)/egg-tables: $(addprefix src/,$(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1) test/egg-tables.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/egg-tables-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/egg-tables-src/" && cd "$(BUILD_DIR)/egg-tables-src" && \
	  $(STRICT) -o ../egg-tables $(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg-tables.kl1

$(BUILD_DIR)/egg-rewrite: $(addprefix src/,$(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg_rewrite.kl1) test/egg-rewrite.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/egg-rewrite-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/egg-rewrite-src/" && cd "$(BUILD_DIR)/egg-rewrite-src" && \
	  $(STRICT) -o ../egg-rewrite $(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg_rewrite.kl1 egg-rewrite.kl1

$(BUILD_DIR)/egg-upstream: $(addprefix src/,$(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg_rewrite.kl1) test/egg-upstream-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/egg-upstream-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/egg-upstream-src/" && cd "$(BUILD_DIR)/egg-upstream-src" && \
	  $(STRICT) -o ../egg-upstream $(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg_rewrite.kl1 egg-upstream-main.kl1

$(BUILD_DIR)/egg-schedule: $(addprefix src/,$(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg_rewrite.kl1 egg_schedule.kl1) test/egg-schedule.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/egg-schedule-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/egg-schedule-src/" && cd "$(BUILD_DIR)/egg-schedule-src" && \
	  $(STRICT) -o ../egg-schedule $(COMMON) datalog.kl1 egraph.kl1 egg_tables.kl1 egg_rewrite.kl1 egg_schedule.kl1 egg-schedule.kl1

$(BUILD_DIR)/prologc: $(addprefix src/,$(COMMON) $(PROLOG) prolog_emit.kl1 prologc_main.kl1) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/prologc-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/prologc-src/" && cd "$(BUILD_DIR)/prologc-src" && \
	  $(STRICT) -o ../prologc $(COMMON) $(PROLOG) prolog_emit.kl1 prologc_main.kl1

$(BUILD_DIR)/chr-oracle: src/chr.kl1 test/chr-oracle-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/chr-oracle-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/chr-oracle-src/" && cd "$(BUILD_DIR)/chr-oracle-src" && \
	  $(STRICT) -o ../chr-oracle chr.kl1 chr-oracle-main.kl1

$(BUILD_DIR)/chr-logic: $(addprefix src/,$(COMMON) datalog.kl1 chr.kl1 chr_logic.kl1) test/chr-logic.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/chr-logic-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/chr-logic-src/" && cd "$(BUILD_DIR)/chr-logic-src" && \
	  $(STRICT) -o ../chr-logic $(COMMON) datalog.kl1 chr.kl1 chr_logic.kl1 chr-logic.kl1

$(BUILD_DIR)/prolog-chr: $(addprefix src/,$(COMMON) $(PROLOG)) test/prolog-chr.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/prolog-chr-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/prolog-chr-src/" && cd "$(BUILD_DIR)/prolog-chr-src" && \
	  $(STRICT) -o ../prolog-chr $(COMMON) $(PROLOG) prolog-chr.kl1

$(BUILD_DIR)/kml-types: $(addprefix src/,$(COMMON) datalog.kl1 kml_integer.kl1 kml_string.kl1 kml_type.kl1 kml_coverage.kl1) test/kml-types.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kml-types-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kml-types-src/" && cd "$(BUILD_DIR)/kml-types-src" && \
	  $(STRICT) -o ../kml-types $(COMMON) datalog.kl1 kml_integer.kl1 kml_string.kl1 kml_type.kl1 kml_coverage.kl1 kml-types.kl1

$(BUILD_DIR)/kml-integer: src/kml_integer.kl1 test/kml-integer-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kml-integer-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kml-integer-src/" && cd "$(BUILD_DIR)/kml-integer-src" && \
	  $(STRICT) -o ../kml-integer kml_integer.kl1 kml-integer-main.kl1

$(BUILD_DIR)/kml-lexer: src/term.kl1 src/kml_string.kl1 src/kml_lex.kl1 test/kml-lexer.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kml-lexer-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kml-lexer-src/" && cd "$(BUILD_DIR)/kml-lexer-src" && \
	  $(STRICT) -o ../kml-lexer term.kl1 kml_string.kl1 kml_lex.kl1 kml-lexer.kl1

$(BUILD_DIR)/kml-table: src/kml_string.kl1 src/kml_table.kl1 test/kml-table-main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/kml-table-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/kml-table-src/" && cd "$(BUILD_DIR)/kml-table-src" && \
	  $(STRICT) -o ../kml-table kml_string.kl1 kml_table.kl1 kml-table-main.kl1

$(BUILD_DIR)/metamath-replay: src/term.kl1 src/subst.kl1 src/metamath_replay.kl1 src/kml_string.kl1 src/kml_table.kl1 test/metamath-replay.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/metamath-replay-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/metamath-replay-src/" && cd "$(BUILD_DIR)/metamath-replay-src" && \
	  $(STRICT) -o ../metamath-replay term.kl1 subst.kl1 metamath_replay.kl1 kml_string.kl1 kml_table.kl1 metamath-replay.kl1

$(BUILD_DIR)/metamath: $(addprefix src/,$(COMMON) metamath_replay.kl1 metamath_source.kl1 metamath_db.kl1 kml_string.kl1 kml_table.kl1 metamath_files.kl1 metamath_main.kl1) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/metamath-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/metamath-src/" && cd "$(BUILD_DIR)/metamath-src" && \
	  $(STRICT) -o ../metamath $(COMMON) metamath_replay.kl1 metamath_source.kl1 metamath_db.kl1 kml_string.kl1 kml_table.kl1 metamath_files.kl1 metamath_main.kl1

$(BUILD_DIR)/mm0-binary: src/mm0_binary.kl1 src/mm0_names.kl1 src/mm0_formula.kl1 src/mm0_unify.kl1 src/mm0_replay.kl1 src/term.kl1 src/subst.kl1 test/mm0-binary.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/mm0-binary-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/mm0-binary-src/" && cd "$(BUILD_DIR)/mm0-binary-src" && \
	  $(STRICT) -o ../mm0-binary term.kl1 subst.kl1 mm0_binary.kl1 mm0_names.kl1 mm0_formula.kl1 mm0_unify.kl1 mm0_replay.kl1 mm0-binary.kl1

$(BUILD_DIR)/mm0-check: $(addprefix src/,$(COMMON) mm0_binary.kl1 mm0_names.kl1 mm0_source.kl1 mm0_formula.kl1 mm0_elaborate.kl1 mm0_unify.kl1 mm0_replay.kl1 mm0_db.kl1 mm0_pair.kl1 mm0_main.kl1) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/mm0-check-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/mm0-check-src/" && cd "$(BUILD_DIR)/mm0-check-src" && \
	  $(STRICT) -o ../mm0-check $(COMMON) mm0_binary.kl1 mm0_names.kl1 mm0_source.kl1 mm0_formula.kl1 mm0_elaborate.kl1 mm0_unify.kl1 mm0_replay.kl1 mm0_db.kl1 mm0_pair.kl1 mm0_main.kl1

$(BUILD_DIR)/opentheory-read: src/term.kl1 src/subst.kl1 src/mm0_binary.kl1 src/opentheory_source.kl1 src/opentheory_main.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/opentheory-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/opentheory-src/" && cd "$(BUILD_DIR)/opentheory-src" && \
	  $(STRICT) -o ../opentheory-read term.kl1 subst.kl1 mm0_binary.kl1 opentheory_source.kl1 opentheory_main.kl1

OPENTHEORY_CHECK = term.kl1 subst.kl1 kml_runtime.kl1 kml_integer.kl1 kml_string.kl1 kml_table.kl1 mm0_binary.kl1 opentheory_source.kl1 opentheory_check_main.kl1
$(BUILD_DIR)/opentheory-check: $(BUILD_DIR)/kmlc src/hol_kernel.kml src/opentheory_vm.kml $(addprefix src/,$(OPENTHEORY_CHECK)) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/opentheory-check-src"
	{ cat src/hol_kernel.kml src/opentheory_vm.kml && printf '\nOpenTheory.verify\n'; } | "$(BUILD_DIR)/kmlc" source > "$(BUILD_DIR)/opentheory-check-src/kml_program.kl1"
	cp $(filter %.kl1,$^) "$(BUILD_DIR)/opentheory-check-src/"
	cd "$(BUILD_DIR)/opentheory-check-src" && $(STRICT) -o ../opentheory-check $(OPENTHEORY_CHECK) kml_program.kl1

$(BUILD_DIR)/pattern-unify: src/term.kl1 src/subst.kl1 src/pattern_unify.kl1 test/pattern-unify.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/pattern-unify-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/pattern-unify-src/" && cd "$(BUILD_DIR)/pattern-unify-src" && \
	  $(STRICT) -o ../pattern-unify term.kl1 subst.kl1 pattern_unify.kl1 pattern-unify.kl1

$(BUILD_DIR)/lambda-prolog: src/term.kl1 src/subst.kl1 src/pattern_unify.kl1 src/lambda_prolog.kl1 test/lambda-prolog.kl1 tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/lambda-prolog-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/lambda-prolog-src/" && cd "$(BUILD_DIR)/lambda-prolog-src" && \
	  $(STRICT) -o ../lambda-prolog term.kl1 subst.kl1 pattern_unify.kl1 lambda_prolog.kl1 lambda-prolog.kl1

LPROLOG = $(COMMON) kml_string.kl1 pattern_unify.kl1 lambda_prolog.kl1 lambda_prolog_source.kl1 lambda_prolog_main.kl1
$(BUILD_DIR)/lprolog: $(addprefix src/,$(LPROLOG)) tools/klic-strict.sh Makefile
	mkdir -p "$(BUILD_DIR)/lprolog-src" && cp $(filter %.kl1,$^) "$(BUILD_DIR)/lprolog-src/" && cd "$(BUILD_DIR)/lprolog-src" && \
	  $(STRICT) -o ../lprolog $(LPROLOG)
