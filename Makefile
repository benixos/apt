IMAGE ?= benixos-apt-tools

.PHONY: image test hygiene shell

image:
	docker build -q -t $(IMAGE) tools

# Runs the end-to-end test in Ubuntu 26.04 with throwaway keys. Needs Docker.
test: image
	docker run --rm -v "$(CURDIR)":/src:ro $(IMAGE) bash /src/tests/e2e.sh

hygiene:
	bash tools/hygiene-check.sh

# A shell in the tool image with the repository mounted read-only at /src.
shell: image
	docker run --rm -it -v "$(CURDIR)":/src:ro $(IMAGE) bash
