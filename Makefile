.PHONY: setup
setup:
	@git config core.hooksPath .githooks
	@pip install -r requirements.txt

tfvars := ${SECRETS_DIR}/terraform.tfvars
params_yaml := ${SECRETS_DIR}/params.yaml

define TFVARS
project_root = "$(PROJECT_DIR)"
domain = "$(shell yq e .domain $(params_yaml))"

image_name = "$(shell yq e .image_name $(params_yaml))"

ssh_authorized_keys = $(shell yq --output-format json .ssh.authorized_keys $(params_yaml))
users = "$(shell yq --output-format json .users $(params_yaml) | sed 's/"/\\"/g')"

primary = "$(shell yq e .nameservers.primary $(params_yaml))"
secondaries = $(shell yq --output-format json .nameservers.secondaries $(params_yaml))
resolver_ips = $(shell yq --output-format json .nameservers.resolver_ips $(params_yaml))
auth_ips = $(shell yq --output-format json .nameservers.auth_ips $(params_yaml))
management_ips = $(shell yq --output-format json .nameservers.management_ips $(params_yaml))
ipv6_prefix = "$(shell yq e .nameservers.ipv6_prefix $(params_yaml))"

cpus = $(shell yq e .node.cpus $(params_yaml))
memory = $(shell yq e .node.memory $(params_yaml))
disk_size = $(shell yq e .node.disk_size $(params_yaml))

nutanix_username = "$(shell yq e .nutanix.username $(params_yaml))"
nutanix_password = "$(shell sops --decrypt --extract '["nutanix"]["password"]' $(params_yaml))"
nutanix_prism_central = "$(shell yq e .nutanix.prism_central $(params_yaml))"
nutanix_cluster_name = "$(shell yq e .nutanix.cluster $(params_yaml))"
nutanix_storage_container = $(shell yq e '.nutanix.storage_container // "null"' $(params_yaml))

infra_subnet = "$(shell yq e '.subnets.infra // "infra"' $(params_yaml))"
management_subnet = "$(shell yq e '.subnets.management // "management"' $(params_yaml))"

octodns_allowed_ranges = $(shell yq --output-format json .octodns.allowed_ranges $(params_yaml))

tailscale_auth_key = "$(shell sops --decrypt --extract '["tailscale"]["auth_key"]' $(params_yaml) 2>/dev/null || echo '')"
endef

.PHONY: tfvars
tfvars: $(tfvars)

export TFVARS
$(tfvars): $(params_yaml) 
	@echo "$$TFVARS" > $@
	@echo 'tls_cert = <<-EOF' >> $@
	@sops --decrypt --extract '["tls"]["cert"]' $(params_yaml) >> $@
	@echo 'EOF' >> $@
	@echo 'tls_key = <<-EOF' >> $@
	@sops --decrypt --extract '["tls"]["key"]' $(params_yaml) >> $@
	@echo 'EOF' >> $@
	@echo 'tls_ca = <<-EOF' >> $@
	@sops --decrypt --extract '["tls"]["ca"]' $(params_yaml) >> $@
	@echo 'EOF' >> $@

.PHONY: init
init: $(tfvars)
	@(cd $(DEPLOY_DIR)/terraform && terraform init)

.PHONY: servers
servers: $(tfvars)
	@(cd ${DEPLOY_DIR}/terraform && terraform apply -var-file $(tfvars) --auto-approve)

.PHONY: plan
plan: $(tfvars)
	@(cd ${DEPLOY_DIR}/terraform && terraform plan -var-file $(tfvars))

.PHONY: destroy
destroy: $(tfvars)
	@(cd ${DEPLOY_DIR}/terraform && terraform destroy -var-file $(tfvars) --auto-approve)

.PHONY: clean
clean:
	@rm -f $(tfvars)

.PHONY: encrypt
encrypt:
	@sops --encrypt --in-place $(params_yaml)

.PHONY: decrypt
decrypt:
	@sops --decrypt --in-place $(params_yaml)

.PHONY: output
output:
	@(cd ${DEPLOY_DIR}/terraform && terraform output)

.PHONY: show-tsig
show-tsig:
	@(cd ${DEPLOY_DIR}/terraform && terraform output -raw tsig_secret)

.PHONY: dns
dns: servers force\:sync

sync: zones/*.yaml zones
	octodns-sync --config-file octodns.yaml --doit

dry-run\:sync: zones/*.yaml zones
	octodns-sync --config-file octodns.yaml 

force\:sync: zones/*.yaml zones
	octodns-sync --config-file octodns.yaml --doit --force
