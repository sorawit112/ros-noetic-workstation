# RViz (native)

## Requirements
Ubuntu 20.04 with ROS Noetic: `sudo apt install ros-noetic-desktop-full`
No Docker, no SSH config needed.

## Run
Connect to the robot network, then:

```bash
bash run_rviz.sh TCF_BOX_3 ONE_SHOT 19.214.4.101   # example IP
bash run_rviz.sh                                   # asks for everything
```

The script sets the route (asks for your sudo password only if a change is needed),
detects your IP, renames the namespace and opens RViz.

## Files
| File | Purpose |
|---|---|
| `robots.conf` | Robot name and IP list. Fill it once and share it. |
| `settings.env` | ROS master and subnets |
| `config/` | RViz templates, never modified by the script |
| `generated/` | Per-robot copies, rebuilt on every run |

## Saving layout changes
Ctrl+S saves into `generated/`, which is overwritten next run.
To keep a change, use *File > Save Config As* into `config/`.
A new file there is picked up automatically as a new CONFIG name.

## Troubleshooting
- Topics listed but no data: check `ROS_IP` printed at start, or set `MY_ROS_IP` in `settings.env`.
  A laptop firewall (`ufw`) can also block incoming ROS connections.
- Wrong or empty displays: the robot name must match the namespace exactly (`rostopic list`).
