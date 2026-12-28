# Nutanix cluster reference
data "nutanix_cluster" "cluster" {
  name = var.nutanix_cluster_name
}

# Infrastructure subnet for DNS services
data "nutanix_subnet" "infra" {
  subnet_name = var.infra_subnet
}

# Management subnet for SSH access
data "nutanix_subnet" "management" {
  subnet_name = var.management_subnet
}

# Ubuntu cloud image for nameservers
data "nutanix_image" "ubuntu_cloud_image" {
  image_name = var.image_name
}

# Generate TSIG key for OctoDNS zone updates
resource "random_password" "tsig_secret" {
  length  = 32
  special = false
}

# Random suffix for unique VM names (in case of recreation)
resource "random_id" "primary" {
  byte_length = 2
}

resource "random_id" "secondary" {
  count       = length(var.secondaries)
  byte_length = 2
}

# UUIDs for cloud-init instance identification
resource "random_uuid" "primary" {}

resource "random_uuid" "secondary" {
  count = length(var.secondaries)
}

# Computed locals for template rendering
locals {
  # Base64-encoded TSIG secret for Knot DNS
  tsig_secret = base64encode(random_password.tsig_secret.result)

  # Zones served by authoritative DNS
  dns_zones = [
    "lab.shortrib.net",
    "shortrib.net",
    "shortrib.dev",
    "shortrib.app",
    "shortrib.run",
    "shortrib.io",
    "shortrib.sh",
    "shortrib.life"
  ]

  # AD zones conditional-forwarded straight to their domain controllers (plain
  # DNS — Samba does not do DoT). These live inside forwarded zones (e.g.
  # id.shortrib.io is under shortrib.io), and a forwarding resolver won't chase a
  # sub-delegation's referral — so we forward the AD zone directly to the DC.
  ad_forwards = [
    {
      zone    = "id.shortrib.io"
      servers = ["10.105.0.250", "2600:4040:5c41:94b5::250"] # ledger (Samba AD DC)
    }
  ]

  # Names inside internal zones that CNAME out to public names. The auth servers
  # only return the CNAME and a forwarding resolver won't chase it, so send these
  # names to a public recursive resolver (DoT) that returns the whole chain.
  public_forwards = [
    "login.shortrib.io", # Okta custom domain
  ]
  public_resolvers = ["1.1.1.1", "1.0.0.1", "2606:4700:4700::1111", "2606:4700:4700::1001"]
}
