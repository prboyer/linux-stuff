FROM automaticrippingmachine/automatic-ripping-machine:latest
RUN /bin/sh -c "apt update -y"
RUN /bin/sh -c "apt install -y jq"
CMD ["/sbin/my_init"]
WORKDIR /home/arm