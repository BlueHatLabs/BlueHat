#include <FL/Fl.H>
#include <FL/Fl_Window.H>
#include <FL/Fl_Box.H>
#include <FL/Fl_Button.H>
#include <FL/fl_ask.H>
#include <unistd.h>
#include <cstdio>
#include <string>

static std::string capture(const char *cmd){
 FILE *f=popen(cmd,"r");
 if(!f)return {};
 char b[256];
 std::string out;
 while(fgets(b,sizeof b,f))out+=b;
 pclose(f);
 return out;
}

static void launch_installer(Fl_Widget*,void*){
 pid_t p=fork();
 if(p==0){
  execl("/usr/bin/sudo","sudo","/usr/bin/bluehat-installer",(char*)nullptr);
  _exit(127);
 }
 if(p<0)fl_alert("Unable to start the installer.");
}

static void system_info(Fl_Widget*,void*){
 std::string version=capture("uname -sr");
 std::string memory=capture("awk '/MemTotal/ {printf \"%.0f MB RAM\", $2/1024}' /proc/meminfo");
 fl_message("BlueHat Linux\nLinux %s\n%s\n\nLinux From Scratch 13.1",version.c_str(),memory.c_str());
}

static void reboot_system(Fl_Widget*,void*){
 if(fl_choice("Restart BlueHat Linux now?","Cancel","Restart",nullptr)==1)
  execl("/usr/bin/sudo","sudo","/usr/bin/systemctl","reboot",(char*)nullptr);
}

static void poweroff_system(Fl_Widget*,void*){
 if(fl_choice("Power off this computer?","Cancel","Power Off",nullptr)==1)
  execl("/usr/bin/sudo","sudo","/usr/bin/systemctl","poweroff",(char*)nullptr);
}

int main(){
 Fl::scheme("gtk+");
 auto *window=new Fl_Window(820,560,"BlueHat Linux");
 window->color(fl_rgb_color(17,23,35));
 auto*title=new Fl_Box(48,38,724,58,"BlueHat");
 title->labelfont(FL_BOLD);
 title->labelsize(42);
 title->labelcolor(fl_rgb_color(239,190,75));
 title->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 auto*subtitle=new Fl_Box(50,102,700,28,"A lightweight Linux system, ready to use.");
 subtitle->labelsize(16);
 subtitle->labelcolor(fl_rgb_color(215,220,230));
 subtitle->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 auto*line=new Fl_Box(50,150,720,2,"");
 line->box(FL_FLAT_BOX);
 line->color(fl_rgb_color(65,75,92));
 auto*install=new Fl_Button(50,195,345,112,"Install BlueHat");
 install->labelsize(23);
 install->labelfont(FL_BOLD);
 install->color(fl_rgb_color(190,145,48));
 install->labelcolor(FL_WHITE);
 install->callback(launch_installer);
 auto*info=new Fl_Button(425,195,345,112,"System Information");
 info->labelsize(21);
 info->color(fl_rgb_color(43,55,76));
 info->labelcolor(FL_WHITE);
 info->callback(system_info);
 auto*reboot=new Fl_Button(50,345,345,76,"Restart");
 reboot->labelsize(19);
 reboot->color(fl_rgb_color(43,55,76));
 reboot->labelcolor(FL_WHITE);
 reboot->callback(reboot_system);
 auto*power=new Fl_Button(425,345,345,76,"Shut Down");
 power->labelsize(19);
 power->color(fl_rgb_color(43,55,76));
 power->labelcolor(FL_WHITE);
 power->callback(poweroff_system);
 auto*footer=new Fl_Box(50,490,720,24,"BlueHat Linux  |  Linux From Scratch 13.1");
 footer->labelsize(13);
 footer->labelcolor(fl_rgb_color(145,155,170));
 footer->align(FL_ALIGN_LEFT|FL_ALIGN_INSIDE);
 window->end();
 window->show();
 return Fl::run();
}
