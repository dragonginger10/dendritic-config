alias b := build
alias t := test

build:
  go build ./...

test:
  go test ./...

fmt:
  goimports -w .

lint:
  golangci-lint run
