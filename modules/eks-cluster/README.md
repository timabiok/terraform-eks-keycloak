# EKS Cluster Module

This module mirrors the [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster) implementation (VPC + EKS via terraform-aws-modules/vpc and terraform-aws-modules/eks) **without** provider blocks, so the root module can call it with `count` when `create_eks_cluster = true`.

Variable names and behavior match the upstream repo. See the [terraform-eks-cluster README](https://github.com/timabiok/terraform-eks-cluster#readme) for full documentation.
