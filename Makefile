.PHONY: setup lint lint-yaml lint-md fix

setup:
	pre-commit install

lint:
	pre-commit run --all-files

lint-yaml:
	pre-commit run yamllint --all-files

lint-md:
	pre-commit run markdownlint-cli2 --all-files

# Fixers exit non-zero when they change a file, so the lint run decides the result
fix:
	-@pre-commit run --hook-stage manual --all-files
	@$(MAKE) lint
