.PHONY: check verify connect fmt
check:   ; scripts/00-check-prereqs.sh
verify:  ; scripts/02-verify.sh
connect: ; scripts/03-connect.sh
fmt:     ; terraform -chdir=terraform fmt -recursive
