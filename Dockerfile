# ---------------------------------------------------------------------
# Stage 0: build a modern Mesa (+libdrm) for new AMD iGPUs (e.g. Radeon 820M / RDNA 3.5).
# Focal ships Mesa 21.2 which cannot initialise these GPUs.
# ---------------------------------------------------------------------
FROM osrf/ros:noetic-desktop-full AS mesa-build
ENV DEBIAN_FRONTEND=noninteractive
ARG LLVM_VER=20
ARG LIBDRM_VER=2.4.124
ARG MESA_VER=25.0.7
RUN apt-get update && apt-get install -y wget gnupg ca-certificates software-properties-common \
    && wget -qO- https://apt.llvm.org/llvm-snapshot.gpg.key | gpg --dearmor > /etc/apt/trusted.gpg.d/llvm.gpg \
    && echo "deb http://apt.llvm.org/focal/ llvm-toolchain-focal-${LLVM_VER} main" > /etc/apt/sources.list.d/llvm.list \
    && apt-get update && apt-get install -y \
       build-essential pkg-config python3-pip python3-mako python3-yaml flex bison ninja-build cmake \
       llvm-${LLVM_VER}-dev libllvm${LLVM_VER} libelf-dev libexpat1-dev zlib1g-dev libzstd-dev \
       libx11-dev libxext-dev libxfixes-dev libxcb1-dev libxcb-dri2-0-dev libxcb-dri3-dev libxcb-glx0-dev \
       libxcb-present-dev libxcb-randr0-dev libxcb-shm0-dev libxcb-sync-dev libxcb-xfixes0-dev \
       libxshmfence-dev libxxf86vm-dev libxrandr-dev libglvnd-dev libpciaccess-dev xz-utils \
    && rm -rf /var/lib/apt/lists/* \
    && pip3 install --no-cache-dir "meson>=1.4,<1.8" "mako" "packaging" "pyyaml"
ENV PATH=/usr/lib/llvm-${LLVM_VER}/bin:$PATH
RUN apt-get update && apt-get install -y glslang-tools libx11-xcb-dev libxcb-keysyms1-dev && rm -rf /var/lib/apt/lists/*
RUN wget -q https://dri.freedesktop.org/libdrm/libdrm-${LIBDRM_VER}.tar.xz && tar xf libdrm-${LIBDRM_VER}.tar.xz \
    && cd libdrm-${LIBDRM_VER} \
    && meson setup build --prefix=/usr --libdir=lib/x86_64-linux-gnu -Dintel=disabled -Dnouveau=disabled \
         -Dradeon=enabled -Damdgpu=enabled -Dvmwgfx=disabled -Dtests=false -Dvalgrind=disabled -Dcairo-tests=disabled \
    && ninja -C build && DESTDIR=/out ninja -C build install && ninja -C build install
RUN wget -q https://archive.mesa3d.org/mesa-${MESA_VER}.tar.xz && tar xf mesa-${MESA_VER}.tar.xz \
    && cd mesa-${MESA_VER} \
    && meson setup build --prefix=/usr --libdir=lib/x86_64-linux-gnu -Dbuildtype=release \
         -Dplatforms=x11 -Dgallium-drivers=radeonsi,llvmpipe,softpipe -Dvulkan-drivers=amd \
         -Dglx=dri -Degl=enabled -Dgbm=enabled -Dgles1=disabled -Dgles2=enabled -Dglvnd=enabled \
         -Dllvm=enabled -Dshared-llvm=enabled -Dvideo-codecs= -Dgallium-va=disabled -Dgallium-vdpau=disabled \
         -Dgallium-xa=disabled -Dgallium-opencl=disabled -Dlmsensors=disabled -Dvalgrind=disabled -Dtools= \
    && ninja -C build && DESTDIR=/out ninja -C build install

# Use ROS Noetic Desktop Full as base
FROM osrf/ros:noetic-desktop-full

# Avoid prompts during installation
ENV DEBIAN_FRONTEND=noninteractive

# 1. Install Networking, AMD GPU Drivers, and General Dependencies
RUN apt-get update && apt-get install -y \
    net-tools iputils-ping iproute2 curl wget git vim gpg terminator python3-pip \
    libgl1-mesa-dri libgl1-mesa-glx libgl1-mesa-dev mesa-utils mesa-vulkan-drivers libglx-mesa0 \
    xvfb x11vnc fluxbox supervisor feh \
    && rm -rf /var/lib/apt/lists/*
    
# Create the fluxbox settings directory and download bg
RUN mkdir -p /root/.fluxbox
RUN mkdir -p /usr/share/wallpapers && \
    curl -L https://images.wallpapersden.com/image/download/dark-black-abstract-art_aWltaGeUmZqaraWkpJRmbmdlrWZnZWU.jpg -o /usr/share/wallpapers/background.jpg
    
# Create Terminal config
RUN mkdir -p /root/.config/terminator/

# Copy the fluxbox menu file 
COPY fluxbox-menu /root/.fluxbox/menu
# Copy the rviz launcher wrapper (uses $RVIZ_CONFIG)
COPY rviz-default /usr/local/bin/rviz-default
COPY gl-run /usr/local/bin/gl-run
RUN chmod +x /usr/local/bin/rviz-default /usr/local/bin/gl-run
# Copy the teminal config
COPY terminator-config /root/.config/terminator/config

# Configure Fluxbox to use the dark wallpaper and custom menu
# Configure wallpaper
RUN echo "session.screen0.rootCommand: feh --bg-fill /usr/share/wallpapers/background.jpg" >> /root/.fluxbox/init && \
    echo "session.menuFile: /root/.fluxbox/menu" >> /root/.fluxbox/init

# 1b. Install VirtualGL (renders OpenGL apps on the GPU via /dev/dri, copies frames to Xvfb)
RUN wget -q https://github.com/VirtualGL/virtualgl/releases/download/3.1/virtualgl_3.1_amd64.deb -O /tmp/vgl.deb \
    && apt-get update && apt-get install -y /tmp/vgl.deb libegl1 libegl1-mesa libglu1-mesa \
    && rm -f /tmp/vgl.deb && rm -rf /var/lib/apt/lists/*

# 2. Install VS Code
RUN wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > packages.microsoft.gpg \
    && install -D -o root -g root -m 644 packages.microsoft.gpg /etc/apt/keyrings/packages.microsoft.gpg \
    && sh -c 'echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" > /etc/apt/sources.list.d/vscode.list' \
    && rm -f packages.microsoft.gpg \
    && apt-get update && apt-get install -y code \
    && rm -rf /var/lib/apt/lists/*

# 2b. Overlay the modern Mesa/libdrm built in stage 0 (needs the LLVM runtime it was built against).
# Done after all other apt installs so no distro Mesa package overwrites it; packages are held
# so a later apt upgrade inside the container doesn't silently revert to Mesa 21.2.
ARG LLVM_VER=20
RUN wget -qO- https://apt.llvm.org/llvm-snapshot.gpg.key | gpg --dearmor > /etc/apt/trusted.gpg.d/llvm.gpg \
    && echo "deb http://apt.llvm.org/focal/ llvm-toolchain-focal-${LLVM_VER} main" > /etc/apt/sources.list.d/llvm.list \
    && apt-get update && apt-get install -y libllvm${LLVM_VER} \
    && rm -rf /var/lib/apt/lists/*
COPY --from=mesa-build /out/ /
RUN ldconfig && apt-mark hold libgl1-mesa-dri libglx-mesa0 libegl-mesa0 libgbm1 mesa-vulkan-drivers \
       libdrm2 libdrm-amdgpu1 libdrm-radeon1 libdrm-common libgl1-mesa-glx libegl1-mesa

# 3. Install noVNC and Websockify
RUN git clone https://github.com/novnc/noVNC.git /opt/noVNC \
    && git clone https://github.com/novnc/websockify /opt/noVNC/utils/websockify \
    && ln -s /opt/noVNC/vnc.html /opt/noVNC/index.html \
    && chmod +x /opt/noVNC/utils/novnc_proxy

# 4. Setup Directories and Permissions
RUN mkdir -p /tmp/.X11-unix && chmod 1777 /tmp/.X11-unix && \
    mkdir -p /etc/supervisor/conf.d

# 5. Pre-install ROS VS Code Extension
RUN code --user-data-dir=/root --no-sandbox --install-extension ms-iot.vscode-ros \
         --install-extension ms-vscode.cpptools \
         --install-extension twxs.cmake \
         --install-extension ms-python.python

# 6. Configure ROS Environment and VS Code Alias
RUN echo "source /opt/ros/noetic/setup.bash" >> /root/.bashrc && \
    echo "if [ -f /root/catkin_ws/devel/setup.bash ]; then source /root/catkin_ws/devel/setup.bash; fi" >> /root/.bashrc && \
    echo "alias code='code --user-data-dir=/root --no-sandbox'" >> /root/.bashrc

# 7. Finalize Environment
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
ENV DISPLAY=:99
ENV SCREEN_RESOLUTION=1920x1080
# GPU rendering via VirtualGL (see /usr/local/bin/gl-run); no forced software rendering.
# "egl" = first EGL device. Naming /dev/dri/renderD128 directly fails ("Invalid EGL device") in VGL 3.1.
ENV VGL_DISPLAY=egl

EXPOSE 6080

CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]
