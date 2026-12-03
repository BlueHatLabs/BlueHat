#include <FL/Fl.H>
#include <FL/Fl_Window.H>
#include <FL/Fl_Box.H>
#include <FL/Fl_Button.H>
#include <FL/Fl_Choice.H>
#include <FL/Fl_Secret_Input.H>
#include <FL/Fl_Progress.H>
#include <FL/Fl_PNG_Image.H>
#include <FL/fl_ask.H>
#include <sys/wait.h>
#include <unistd.h>
#include <sys/stat.h>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
static Fl_Window *w; static Fl_Choice *drive; static Fl_Secret_Input *pw,*pw2; static Fl_Box *msg; static Fl_Progress *bar; static std::vector<std::string> devs;
static std::string capture(const char *cmd){FILE*f=popen(cmd,"r");if(!f)return{};char b[256];std::string s;while(fgets(b,sizeof b,f))s+=b;pclose(f);while(!s.empty()&&(s.back()=='\n'||s.back()=='\r'))s.pop_back();return s;}
static bool run(const std::string&c){pid_t p=fork();if(!p){execl("/bin/sh","sh","-c",c.c_str(),(char*)0);_exit(127);}if(p<0)return false;int s=0;while(waitpid(p,&s,WNOHANG)==0)Fl::wait(.1);return WIFEXITED(s)&&WEXITSTATUS(s)==0;}
static std::string quote(const std::string&s){std::string o="'";for(char c:s){if(c=='\'')o+="'\\''";else o+=c;}return o+"'";}
static void refresh(){drive->clear();devs.clear();std::istringstream in(capture("lsblk -dnpo NAME,SIZE,MODEL,TYPE | awk '$4==\"disk\" {print $1 \"|\" $2 \" \" $3}'"));std::string l;while(std::getline(in,l)){auto n=l.find('|');if(n==std::string::npos)continue;auto d=l.substr(0,n);if(d.rfind("/dev/",0)!=0)continue;devs.push_back(d);auto label=l.substr(n+1)+" ("+d+")";drive->add(label.c_str());}if(!devs.empty())drive->value(0);}
static void progress(const char*s,double p){msg->label(s);bar->value(p);w->redraw();Fl::check();}
static void install_cb(Fl_Widget*,void*){
 int i=drive->value();if(i<0||i>=(int)devs.size()){fl_alert("Select an installation disk.");return;}
 std::string d=devs[i],a=pw->value(),b=pw2->value();if(a.size()<12){fl_alert("Password must contain at least 12 characters.");return;}if(a!=b){fl_alert("Passwords do not match.");return;}
 if(!fl_choice("ALL DATA ON %s WILL BE PERMANENTLY ERASED. Continue?", "Cancel","Erase disk and install",nullptr,d.c_str()))return;
 drive->deactivate();pw->deactivate();pw2->deactivate();
 progress("Creating password hash...",.05);std::ofstream pf("/tmp/bluehat-pw");pf<<a;pf.close();chmod("/tmp/bluehat-pw",0600);std::string h=capture("openssl passwd -6 -stdin < /tmp/bluehat-pw");unlink("/tmp/bluehat-pw");
 if(h.rfind("$6$",0)!=0){fl_alert("Password hashing failed.");drive->activate();pw->activate();pw2->activate();return;}
 std::string part=(d.find("nvme")!=std::string::npos||d.find("mmcblk")!=std::string::npos)?d+"p1":d+"1";
 std::ofstream f("/tmp/bluehat-install.sh");f<<"#!/bin/bash\nset -eu\nD="<<quote(d)<<"\nP="<<quote(part)<<"\nH="<<quote(h)<<"\n";
 f<<"sfdisk --wipe always \"$D\" <<'EOF'\nlabel: dos\nunit: sectors\nstart=2048, type=83, bootable\nEOF\nsync\npartprobe \"$D\" 2>/dev/null || true\nsleep 2\ntest -b \"$P\"\n";
 f<<"mkfs.ext4 -F -L BLUEHAT \"$P\"\nmkdir -p /mnt/bluehat\nmount \"$P\" /mnt/bluehat\ncp -a /var/lib/bluehat/live-root/. /mnt/bluehat\n";
 f<<"mkdir -p /mnt/bluehat/dev /mnt/bluehat/proc /mnt/bluehat/sys /mnt/bluehat/run /mnt/bluehat/tmp /mnt/bluehat/boot/grub\nchmod 1777 /mnt/bluehat/tmp\ncp /boot/vmlinuz /mnt/bluehat/boot/vmlinuz\ncat > /mnt/bluehat/etc/fstab <<'FSTAB'\nLABEL=BLUEHAT / ext4 defaults 1 1\nproc /proc proc nosuid,noexec,nodev 0 0\nsysfs /sys sysfs nosuid,noexec,nodev 0 0\ndevpts /dev/pts devpts gid=5,mode=620 0 0\ntmpfs /run tmpfs mode=0755,nosuid,nodev 0 0\ntmpfs /tmp tmpfs mode=1777,nosuid,nodev 0 0\nFSTAB\nU=$(blkid -s UUID -o value \"$P\")\ntest -n \"$U\"\nprintf 'root:%s:19700:0:99999:7:::\\n' \"$H\" > /mnt/bluehat/etc/shadow\nchmod 600 /mnt/bluehat/etc/shadow\n";
 f<<"cat > /mnt/bluehat/boot/grub/grub.cfg <<EOF\nset timeout=3\nset default=0\nmenuentry 'BlueHat Linux' {\n search --no-floppy --fs-uuid --set=root $U\n linux /boot/vmlinuz root=UUID=$U rootfstype=ext4 rw rootwait quiet loglevel=0\n}\nEOF\ngrub-install --target=i386-pc --boot-directory=/mnt/bluehat/boot --recheck \"$D\"\nsync\numount /mnt/bluehat\n";f.close();chmod("/tmp/bluehat-install.sh",0700);
 progress("Partitioning and formatting disk...",.2);bool ok=run("bash /tmp/bluehat-install.sh");unlink("/tmp/bluehat-install.sh");
 if(ok){progress("Installation completed.",1);fl_message("BlueHat Linux is installed. Remove the ISO and reboot.");}else{progress("Installation failed.",0);fl_alert("Installation failed. Verify BIOS/MBR support and disk availability.");}
 drive->activate();pw->activate();pw2->activate();
}
int main(){Fl::scheme("gtk+");w=new Fl_Window(760,540,"BlueHat Linux Installer");w->color(fl_rgb_color(20,25,36));
 auto*t=new Fl_Box(30,25,700,48,"BLUEHAT LINUX");t->labelfont(FL_BOLD);t->labelsize(30);t->labelcolor(fl_rgb_color(239,190,75));t->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 auto*s=new Fl_Box(30,75,700,28,"A clean installation. Your machine, your system.");s->labelcolor(FL_WHITE);s->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 try{auto*im=new Fl_PNG_Image("/usr/share/bluehat/blUE.png");if(im->w()>0){im->scale(100,100,1,1);auto*box=new Fl_Box(625,18,110,110);box->image(im);}}catch(...){}
 auto*l=new Fl_Box(30,140,690,24,"INSTALLATION TARGET");l->labelfont(FL_BOLD);l->labelcolor(fl_rgb_color(239,190,75));l->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 drive=new Fl_Choice(30,170,570,38);auto*r=new Fl_Button(615,170,115,38,"Refresh");r->callback([](Fl_Widget*,void*){refresh();});
 auto*p=new Fl_Box(30,230,690,24,"ROOT PASSWORD (12 CHARACTERS MINIMUM)");p->labelcolor(FL_WHITE);p->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 pw=new Fl_Secret_Input(30,260,330,38,"Password");pw->labelcolor(FL_WHITE);pw2=new Fl_Secret_Input(390,260,340,38,"Confirm");pw2->labelcolor(FL_WHITE);
 msg=new Fl_Box(30,335,700,35,"Ready. No changes are made before confirmation.");msg->labelcolor(FL_WHITE);msg->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 bar=new Fl_Progress(30,380,700,18);bar->minimum(0);bar->maximum(1);bar->value(0);bar->selection_color(fl_rgb_color(239,190,75));
 auto*q=new Fl_Button(30,440,140,48,"Close");q->callback([](Fl_Widget*,void*){w->hide();});auto*go=new Fl_Button(490,440,240,48,"Install BlueHat");go->color(fl_rgb_color(210,165,55));go->callback(install_cb);
 auto*foot=new Fl_Box(30,505,700,20,"Linux From Scratch 13.1 | BIOS/MBR installer");foot->labelcolor(fl_rgb_color(145,155,170));foot->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 refresh();w->end();w->show();return Fl::run();}
