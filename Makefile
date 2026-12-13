.PHONY: up provision test scale shell down destroy

up:         ## create/start VMs and provision everything
	./scripts/up.sh

provision:  ## re-run Ansible (e.g. make provision ARGS="--tags slurm")
	./scripts/provision.sh $(ARGS)

test:       ## run the pitzDaily MPI smoke test through Slurm
	./scripts/test.sh

scale:      ## strong-scaling sweep (make scale ARGS='--ranks "1 2 4" --iters 200')
	./scripts/scale.sh $(ARGS)

shell:      ## log in to the head node as user cfd
	./scripts/shell.sh

down:       ## stop the VMs
	./scripts/down.sh

destroy:    ## delete the VMs completely
	./scripts/down.sh --purge
