resource "aws_ecr_repository" "repo" {
  name = var.project_name

  image_scanning_configuration {
    scan_on_push = true
  }

  force_delete = true

  tags = {
    Name = var.project_name
  }
}


resource "aws_ecs_cluster" "cluster" {
  name = "${var.project_name}-cluster"
}

data "aws_iam_policy_document" "task_exec_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "task_exec_role" {
  name               = "${var.project_name}-task-exec"
  assume_role_policy = data.aws_iam_policy_document.task_exec_assume.json
}

resource "aws_iam_role_policy_attachment" "task_exec_attach" {
  role       = aws_iam_role.task_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "task_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "task_role" {
  name               = "${var.project_name}-task-role"
  assume_role_policy = data.aws_iam_policy_document.task_assume.json
}

resource "aws_ecs_task_definition" "task" {
  family                   = "${var.project_name}-task"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.task_exec_role.arn
  task_role_arn            = aws_iam_role.task_role.arn

  container_definitions = jsonencode([
    {
      name      = "web",
      image     = "${aws_ecr_repository.repo.repository_url}:latest",
      essential = true,
      portMappings = [
        {
          containerPort = 8080,
          protocol      = "tcp"
        }
      ],
      environment = [
        { name = "APP_VERSION", value = "v1" }
      ],
      logConfiguration = {
        logDriver = "awslogs",
        options = {
          awslogs-group         = "/ecs/${var.project_name}",
          awslogs-region        = var.region,
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "service" {
  name            = "${var.project_name}-svc"
  cluster         = aws_ecs_cluster.cluster.id
  task_definition = aws_ecs_task_definition.task.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = [for s in aws_subnet.public : s.id]
    security_groups  = [aws_security_group.ecs_sg.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.tg.arn
    container_name   = "web"
    container_port   = 8080
  }

  depends_on = [
    aws_lb_listener.https_443
  ]
}

data "aws_iam_policy_document" "ecs_services_admin" {
  statement {
    sid = "ECSServiceMgmt"

    actions = [
      "ecs:Describe*",
      "ecs:List*",
      "ecs:UpdateService",
      "ecs:UpdateServicePrimaryTaskSet",
      "ecs:CreateService",
      "ecs:DeleteService",
      "ecs:RegisterTaskDefinition",
      "ecs:DeregisterTaskDefinition",
      "iam:PassRole"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_policy" "ecs_services_admin" {
  name        = "${var.project_name}-ecs-services-admin"
  description = "Permite gestionar únicamente servicios de ECS y task definitions."
  policy      = data.aws_iam_policy_document.ecs_services_admin.json
}

data "aws_iam_policy_document" "ecs_admin_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["*"] # Ajusta al principal real autorizado
    }
  }
}

resource "aws_iam_role" "ecs_services_admin_role" {
  name               = "${var.project_name}-ecs-services-admin-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_admin_assume.json
}

resource "aws_iam_role_policy_attachment" "ecs_admin_attach" {
  role       = aws_iam_role.ecs_services_admin_role.name
  policy_arn = aws_iam_policy.ecs_services_admin.arn
}
