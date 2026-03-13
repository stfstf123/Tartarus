obj-m := tartarus.o

KERNELDIR ?= /lib/modules/$(shell uname -r)/build
PWD := $(shell pwd)
PACKAGE_NAME := tartarus
PACKAGE_VERSION := 0.1

# TODO make a debug version perhaps?
all: 
	$(MAKE) -C $(KERNELDIR) M=$(PWD)

# This target provides a single entrypoint for DKMS installation so users avoid manual file moves and dkms subcommands.
.PHONY: dkms-install
dkms-install:
	bash ./scripts/install-dkms.sh

# This target mirrors DKMS removal so uninstall is as easy as install.
.PHONY: dkms-remove
dkms-remove:
	bash ./scripts/uninstall-dkms.sh

# This target creates a uv-managed virtual environment so the UI has a repeatable Python runtime.
.PHONY: ui-setup
ui-setup:
	uv venv .venv
	uv sync --python .venv/bin/python

# This target gives an obvious command to launch the profile UI through the managed uv environment.
.PHONY: ui
ui: ui-setup
	uv run --python .venv/bin/python python ./linapse/linapse.py

# TODO this clean could probably be *cleaner*
.PHONY: clean
clean:
	@echo Cleaning directory
	rm -f .[!.]*.cmd .[!.]*.o .[!.]*.ko .[!.]*.d *.mod* .[!.]Module.symvers modules.order
