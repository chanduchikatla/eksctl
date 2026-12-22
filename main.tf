resource "aws_instance" "workstation" {
    ami                     = local.ami_id 
    instance_type           = "t3.micro"
    vpc_security_group_ids  = [aws_security_group.workstation.id]
    user_data               = templatefile("workstation.sh.tftpl", {
        aws_access_key = var.aws_access_key 
        aws_secret_key = var.aws_secret_key 
    })

    root_block_device {
        volume_size = 50 
        volume_type = "gp3"
        tags = merge (
            {
                Name = "${var.project}-${var.environment}-workstation"
            }
        )
    }

    tags = merge (
        {
            Name = "${var.project}-${var.environment}-workstation"
        },
        local.common_tags 
    )
}

resource "aws_security_group" "workstation" {
  name        = "allow-all-workstation" # this is for AWS account
  description = "Allow TLS inbound traffic and all outbound traffic"

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  ingress {
    from_port        = 22
    to_port          = 22
    protocol         = "tcp"
    cidr_blocks      =  ["${chomp(data.http.my_public_ip.response_body)}/32"]
  }

  tags = merge(
    {
        Name = "${var.project}-${var.environment}-workstation"
    },
    local.common_tags
  )

  lifecycle {
    create_before_destroy = true
  }
}

resource "terraform_data" "cluster_destroy" {
  input = {
    host     = aws_instance.workstation.public_ip
    password = var.ssh_password
  }

  provisioner "remote-exec" {
    when = destroy
    inline = [
      "eksctl delete cluster -f /home/ec2-user/eksctl/eksctl.yaml --wait"
    ]
    connection {
      type     = "ssh"
      host     = self.input.host
      user     = "ec2-user"
      password = self.input.password
    }
  }
}

# Why self.input instead of aws_instance... or var...

# Terraform has a rule: destroy-time provisioners can only reference self, not other resources or variables. 
# By the time it runs, those other resources may already be gone or their values unavailable.

# So the code works around it:

# input on terraform_data stores host and password in the resource's own state when it is created.
# At destroy time, the provisioner reads them back with self.input.host and self.input.password.