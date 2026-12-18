output "load_balancer_hostname" {
  value = data.aws_lb.gateway.dns_name
}
