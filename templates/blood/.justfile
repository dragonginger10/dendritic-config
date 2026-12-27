alias b := build
alias c := check
alias r := run
alias t := test

check:
  blood check

test:
  blood test

run:
  blood run

build:
  blood build app.main -o app

lint:
  blood lint
