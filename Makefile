.DEFAULT_GOAL := all

MAKEFILE_PATH := $(abspath $(lastword $(MAKEFILE_LIST)))
ROOT_DIR := $(dir $(MAKEFILE_PATH))
PYTHON ?= $(if $(wildcard $(ROOT_DIR)venv/bin/python3),$(ROOT_DIR)venv/bin/python3,python3)
MESON ?= meson

TABLE_GEN_DIR := $(ROOT_DIR)table_gen
BATCH_CONVERT := $(TABLE_GEN_DIR)/batch_convert.py
BATCH_SAMPLE := $(TABLE_GEN_DIR)/batch_sample.py
MRT_SOURCE_DIR ?=
TABLES_DIR ?= $(ROOT_DIR)tables_build
CONVERTED_DIR ?= $(TABLES_DIR)/converted
SAMPLED_DIR ?= $(TABLES_DIR)/sampled
ROUTE_TABLE ?= $(SAMPLED_DIR)/9216/routeviews/rib.20251101.0000/seed_58/routes.bin

BUILD_DIR ?= $(ROOT_DIR)build
CACHE_BUILDER := $(BUILD_DIR)/cache_gen/lulea_builder
RTL_DIR := $(ROOT_DIR)rtl
RTL_CONFIG := $(RTL_DIR)/src/include/lulea_config.svh
RTL_MEM_DIR ?= $(RTL_DIR)/mem
CACHE_TO_MEM := $(RTL_DIR)/scripts/cache_to_mem.py

.PHONY: all rtl-mem tables convert sample

all: tables
	@$(MAKE) --no-print-directory -f "$(MAKEFILE_PATH)" rtl-mem

tables: convert
	@$(MAKE) --no-print-directory -f "$(MAKEFILE_PATH)" sample

convert:
	@printf '[table_gen] Converting MRT archives into %s\n' "$(CONVERTED_DIR)"
	@set -eu; \
	set --; \
	if [ -n "$(MRT_SOURCE_DIR)" ]; then set -- --source "$(MRT_SOURCE_DIR)"; fi; \
	"$(PYTHON)" -u "$(BATCH_CONVERT)" "$$@" --output "$(CONVERTED_DIR)"

sample:
	@printf '[table_gen] Sampling %s into %s\n' "$(CONVERTED_DIR)" "$(SAMPLED_DIR)"
	@"$(PYTHON)" -u "$(BATCH_SAMPLE)" --input "$(CONVERTED_DIR)" --output "$(SAMPLED_DIR)"

rtl-mem:
	@test -f "$(ROUTE_TABLE)" || { \
		printf 'Error: route table not found: %s\nRun make tables or set ROUTE_TABLE to an LRB1 file.\n' "$(ROUTE_TABLE)" >&2; \
		exit 1; \
	}
	@if [ ! -f "$(BUILD_DIR)/build.ninja" ]; then \
		printf '[cache_gen] Configuring Meson in %s\n' "$(BUILD_DIR)"; \
		"$(MESON)" setup "$(BUILD_DIR)" "$(ROOT_DIR)"; \
	fi
	@printf '[cache_gen] Building lulea_builder\n'
	@"$(MESON)" compile -C "$(BUILD_DIR)" lulea_builder
	@set -eu; \
	work_dir=$$(mktemp -d "$(BUILD_DIR)/rtl-mem.XXXXXX"); \
	trap 'rm -rf -- "$$work_dir"' EXIT; \
	printf '[cache_gen] Generating caches from %s\n' "$(ROUTE_TABLE)"; \
	printf 'dump\t%s\t%s\n' "$(ROUTE_TABLE)" "$$work_dir/cache" > "$$work_dir/jobs.tsv"; \
	"$(CACHE_BUILDER)" "$$work_dir/jobs.tsv"; \
	printf '[rtl] Converting the nine caches to Vivado ROM images in %s\n' "$(RTL_MEM_DIR)"; \
	"$(PYTHON)" -u "$(CACHE_TO_MEM)" "$$work_dir/cache" "$(RTL_CONFIG)" "$(RTL_MEM_DIR)"
