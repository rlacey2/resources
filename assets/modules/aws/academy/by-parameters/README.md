# Start-up and Recovery Lab: Launch and Teardown Scripts

These two scripts create and remove the EC2 instances for the **System Start-up and Recovery** lab:

| Script | What it does |
|---|---|
| `launch-lab-ec2.sh` | Launches **srv01**, **helper**, or both (Amazon Linux 2023, t3.micro, us-east-1, key pair vockey), in one subnet, with one security group |
| `cleanup-lab-ec2.sh` | Terminates the chosen instances, deletes their volumes, and deletes the security group when nothing else uses it |

---

## 1. Before you start

You need:

- An active **AWS Academy Learner Lab** session (the dot next to **AWS** is green).
- A terminal where the **AWS CLI** can use your Learner Lab credentials. Either:
  - the **Learner Lab terminal** (the CLI is already set up there), or
  - your own terminal: in Learner Lab choose **AWS Details > AWS CLI: Show**, and copy the text into `~/.aws/credentials`. These credentials stop working when the session ends, so copy them again for each new session.
- The key file **labsuser.pem**, from **AWS Details > Download PEM**, if you will connect with `ssh`.

Copy both scripts into the same folder, then make them runnable:

```bash
chmod 744 launch-lab-ec2.sh cleanup-lab-ec2.sh
chmod 400 labsuser.pem
```

Check that the CLI works:

```bash
aws sts get-caller-identity
```

---

## 2. Launching instances

| Command | Launches |
|---|---|
| `./launch-lab-ec2.sh` | **srv01 only** (the default) |
| `./launch-lab-ec2.sh --helper` | **helper only**, in srv01's subnet |
| `./launch-lab-ec2.sh --both` | **srv01 and helper**, in one subnet |

### Options

Add any of these to the commands above:

| Option | Sets | Default |
|---|---|---|
| `--name NAME` | the server's name | `srv01` |
| `--helper-name NAME` | the helper's name | `helper` |
| `--sg NAME` | the security group's name | `al2023-min-sg` |
| `-h`, `--help` | shows the usage and stops | |

### Examples

```bash
# The usual lab setup: both instances at once
./launch-lab-ec2.sh --both

# srv01 now, helper later (for example, just before Task 6)
./launch-lab-ec2.sh
./launch-lab-ec2.sh --helper

# Your own names and security group
./launch-lab-ec2.sh --both --name web01 --helper-name fixer --sg lab-sg

# Helper for a server that was launched as web01: give the server's name too
./launch-lab-ec2.sh --helper --name web01
```

### What the launch script does

1. **Picks one subnet.** If the server already exists, it uses the server's subnet. Otherwise it picks the first Availability Zone that offers t3.micro and uses the default subnet there. Both instances must share a zone, because Task 6 moves srv01's disk to helper.
2. **Finds the latest Amazon Linux 2023 image.**
3. **Creates the security group if it is missing**, allowing ports 22, 53 (TCP and UDP), 80 and 443 in and out. If the group already exists, it is reused.
4. **Launches each instance** with the same security group, names it, names its root volume (for example `srv01-root`), and sets its hostname, so the prompt shows `srv01` or `helper`.
5. **Waits** until the new instances are running, then prints how to connect.

Example of the end of its output:

```
srv01  i-0abc123def4567890  us-east-1a
  Connect via: ssh -i labsuser.pem ec2-user@3.85.12.34
helper  i-0def456abc7890123  us-east-1a
  Connect via: ssh -i labsuser.pem ec2-user@54.90.1.23
```

### Good to know

- **Safe to run again.** An instance that already exists (running or stopped) is reused, not launched twice.
- **`--helper` needs the server.** If no server with that name exists, the script stops with an error and launches nothing.
- **Choosing the subnet yourself.** To use a particular subnet for a new server, set `SUBNET_ID` first:

  ```bash
  SUBNET_ID=subnet-0123456789abcdef0 ./launch-lab-ec2.sh --both
  ```

- **Public IP addresses change after a stop.** In Task 6, srv01 is stopped and started, so it gets a new address. Run the launch script again to print it; nothing new is launched.

---

## 3. Removing instances

| Command | Removes |
|---|---|
| `./cleanup-lab-ec2.sh` | **srv01 only** (the default) |
| `./cleanup-lab-ec2.sh --helper` | **helper only** |
| `./cleanup-lab-ec2.sh --both` | **srv01 and helper** |

It takes the same `--name`, `--helper-name` and `--sg` options as the launch script, plus:

| Option | Meaning |
|---|---|
| `-y` | do not ask for confirmation |

If you launched with your own names, remove with the same names:

```bash
./cleanup-lab-ec2.sh --both --name web01 --helper-name fixer --sg lab-sg
```

### What the teardown script does

1. **Lists** the instances and volumes it will delete, and asks you to type `yes` (unless you gave `-y`).
2. **Terminates** the instances and waits until they are gone.
3. **Deletes their volumes**, including a root volume left behind by Task 6. Reattaching srv01's root volume in Task 6 switches off "delete on termination", so without this step the volume would survive and keep costing money. A volume still attached to another instance is left alone, with a message.
4. **Deletes the security group only if this lab created it and nothing uses it any more.** Removing srv01 while helper is still running keeps the group. A group created by another script, such as `launch-ec2.sh`, is always kept.

> **Terminating cannot be undone.** The instances and their disks are deleted. Copy anything you want to keep first.

---

## 4. How the scripts fit the lab

| Lab step | Command |
|---|---|
| Setup | `./launch-lab-ec2.sh --both` (or launch srv01 now and helper before Task 6) |
| Task 6, after srv01 is started again | `./launch-lab-ec2.sh` to print srv01's new IP address |
| Clean-up | `./cleanup-lab-ec2.sh --both` |

The worksheet's Setup step that sets the hostnames is already done by the script; running it again does no harm.

---

## 5. Troubleshooting

| Message or problem | What to do |
|---|---|
| `Unable to locate credentials` or `ExpiredToken` | Start the Learner Lab session, then copy the credentials from **AWS Details** again. |
| `Error: no instance named srv01 was found` | Launch the server first, or pass `--name` with the name you used. |
| `Error: use --helper or --both, not both` | Choose one of the two. |
| `Error: the server and helper need different names` | Give `--name` and `--helper-name` different values. |
| `No default subnet found in us-east-1a` | Run again with `SUBNET_ID=subnet-...` set to a subnet in your VPC. |
| `ssh: Permission denied (publickey)` | Use `labsuser.pem` from this session, with `chmod 400 labsuser.pem`, and the user `ec2-user`. |
| `ssh` times out after Task 6 | srv01 has a new IP address after its stop and start; run the launch script again to print it. |
| `Keeping Security Group ...: N network interface(s) still use it` | Another instance still uses the group. Remove that instance, then run the teardown again. |
| `Volume ... is still attached to another instance` | Detach it in the EC2 console (**Volumes > Actions > Detach volume**), then run the teardown again. |
