resource "aws_subnet" "public" {
  for_each                = toset(var.public_subnets)
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = each.value
  map_public_ip_on_launch = true

  # Asegura AZs distintas según el índice en la lista original
  availability_zone = element(
    data.aws_availability_zones.available.names,
    index(var.public_subnets, each.value)
  )

  tags = {
    Name = "${var.project_name}-public-${replace(each.value, "/","-")}"
  }
}
