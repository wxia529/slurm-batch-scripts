# VASP

本页所有提交命令均支持将 `-h` 或 `--help` 作为第一个参数查看用法、参数及默认设置；查看帮助不会提交作业或生成文件。

提交时会在当前目录生成并保留完整的 `myvasp-tmp`，可执行 `sbatch myvasp-tmp` 重提相同作业；再次运行 `myvasp.sh` 会覆盖该文件。

作业启动时会检查所需命令，缺少命令时立即退出。

## 基本要求

1. 脚本名称为 `myvasp.sh`
2. 脚本在 VASP 任务目录中运行，并检查 `INCAR` 和 `POTCAR`，不强制检查 `KPOINTS`
3. 普通任务要求顶层存在 `POSCAR`；VTST/NEB 任务允许顶层没有 `POSCAR`，但必须有至少两个纯数字镜像目录（如 `00`、`01`），且每个镜像目录中都存在 `POSCAR`
4. 支持三个分区：`small`、`community`、`highio`
5. 分区支持简写：`s`、`c`、`h`
6. 默认使用 `small` 分区
7. 支持指定节点数，默认使用 1 个节点；节点数必须是正整数；`highio` 分区最多只能使用 1 个节点
8. 每个节点固定使用 32 个核心
9. MPI 进程总数等于节点数乘以 32
10. Slurm 作业名称使用当前任务目录名称

## VASP 版本和运行类型

`small`、`community` 和 `highio` 分区均默认使用不含 HDF5 的 `6.6.1-vtst-sol-cp-pro`。集群另提供 `6.6.1-vtst-sol-cp-pro-HDF5`，仅在用户明确要求时使用。

第三个参数只用于选择运行类型，默认值为 `std`。

| 参数 | 运行程序 |
| --- | --- |
| 空、`std` | `vasp_std` |
| `gam` | `vasp_gam` |
| `ncl` | `vasp_ncl` |

不在表中的运行类型必须拒绝提交。

## MPI 启动方式

使用 `mpirun -n <MPI 进程总数> <运行程序>` 启动作业。

## 输出和提交记录

1. 标准输出追加写入任务目录中的 `log`，不覆盖已有内容
2. 标准错误写入任务目录中的 `vasp.err`
3. Slurm 成功接收作业后，按照集群通用格式追加任务目录中的 `Batch.log`
4. `Batch.log` 中的任务目录使用当前 VASP 任务目录的绝对路径
5. 普通任务记录 `input=INCAR,POSCAR,POTCAR`；VTST/NEB 任务记录 `input=INCAR,POTCAR,numeric-image-directories/POSCAR`；输出均记录为 `output=log`

## 调用方式

```text
myvasp.sh [queue] [nodes] [type]
```

示例：

```text
myvasp.sh
myvasp.sh community
myvasp.sh h 2
myvasp.sh small 2 gam
myvasp.sh highio ncl
```
