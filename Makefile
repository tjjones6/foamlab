.PHONY: up provision test shell down destroy

up:         ## create/start VMs and provision everything
	./scripts/up.sh

provision:  ## re-run Ansible (e.g. make provision ARGS="--tags slurm")
	./scripts/provision.sh $(ARGS)

test:       ## run the pitzDaily MPI smoke test through Slurm
	./scripts/test.sh

shell:      ## log in to the head node as user cfd
	./scripts/shell.sh

down:       ## stop the VMs
	./scripts/down.sh

destroy:    ## delete the VMs completely
	./scripts/down.sh --purge
