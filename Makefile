.PHONY: setup lint lint-yaml lint-md

setup:
	pre-commit install

lint:
	pre-commit run --all-files

lint-yaml:
	pre-commit run yamllint --all-files

lint-md:
	pre-commit run markdownlint-cli2 --all-files
