
# outputs.tf
output "vpc_id" { value = aws_vpc.jenkins_vpc.id }

output "public_subnet_id" {
  description = "The ID of the public subnet"
  value       = aws_subnet.public_subnet_a.id   # Replace with your actual subnet resource name
}