resource "digitalocean_ssh_key" "laptop" {
  name       = "k8s-ssh-key-laptop"
  public_key = file("./k8s_setup/ssh_keys/do-laptop.pub")
}

resource "digitalocean_ssh_key" "mobile" {
  name       = "k8s-ssh-key-mobile"
  public_key = file("./k8s_setup/ssh_keys/do-mobile.pub")
}


# Create a new Web Droplet in the nyc2 region
resource "digitalocean_droplet" "master" {
  image     = "ubuntu-24-04-x64"
  name      = "k8s-master"
  region    = "blr1"
  size      = "s-2vcpu-4gb"
  ssh_keys  = [digitalocean_ssh_key.laptop.id, digitalocean_ssh_key.mobile.id]
  tags      = ["k8s", "master"]
  user_data = file("./k8s_setup/master.sh")
}

resource "digitalocean_droplet" "worker" {
  image  = "ubuntu-24-04-x64"
  name   = "k8s-worker"
  region = "blr1"
  size   = "s-4vcpu-8gb"

  ssh_keys = [
    digitalocean_ssh_key.laptop.id,
    digitalocean_ssh_key.mobile.id
  ]

  tags = ["k8s", "worker"]

  user_data = templatefile(
    "./k8s_setup/worker.sh.tpl",
    {
      ssh_private_key = file("./k8s_setup/ssh_keys/do-laptop-privatekey")
    }
  )

  lifecycle {
    replace_triggered_by = [digitalocean_droplet.master]
  }
}


#join to the worker node

resource "null_resource" "join_worker" {
  depends_on = [
    digitalocean_droplet.master,
    digitalocean_droplet.worker
  ]

  connection {
    type        = "ssh"
    user        = "root"
    private_key = file("./k8s_setup/ssh_keys/do-laptop-privatekey")
    host        = digitalocean_droplet.worker.ipv4_address
  }

  provisioner "remote-exec" {
    inline = [
      "until ssh -o StrictHostKeyChecking=no root@${digitalocean_droplet.master.ipv4_address} test -f /root/kubeadm_join.sh; do echo 'Waiting for master kubeadm...'; sleep 15; done",
      "scp -o StrictHostKeyChecking=no root@${digitalocean_droplet.master.ipv4_address}:/root/kubeadm_join.sh /root/",
      "chmod +x /root/kubeadm_join.sh",
      "/root/kubeadm_join.sh"
    ]
  }
}
