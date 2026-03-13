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
	sudo dkms remove -m $(PACKAGE_NAME) -v $(PACKAGE_VERSION) --all

# This target gives an obvious command to launch the profile UI without remembering paths.
.PHONY: ui
ui:
	python3 ./linapse/linapse.py

# TODO this clean could probably be *cleaner*
.PHONY: clean
clean:
	@echo Cleaning directory
	rm -f .[!.]*.cmd .[!.]*.o .[!.]*.ko .[!.]*.d *.mod* .[!.]Module.symvers modules.order
