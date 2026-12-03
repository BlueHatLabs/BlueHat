#include <fstream>
#include <iostream>
#include <string>
static void reset(){ std::cout << "\033[0m"; }
static void banner(){
 std::ifstream f("/usr/share/bluehat/logo.ans");
 if(f){ std::cout << f.rdbuf(); reset(); return; }
 std::cout << "\033[1;36m  ____  _          _   _       _\n | __ )| |_   _  ___| | | | __ _| _\n |  _ \\| | | | |/ _ \\ |_| |/ _ | __|\n | |_) | | |_| |  __/  _  | (_| | _\n |____/|_|\\__,_|\\___|_| |_|\\__,_|\\__|\033[0m\n";
}
int main(int argc,char**argv){
 std::string cmd=argc>1?argv[1]:"banner";
 if(cmd=="banner"){banner();return 0;}
 if(cmd=="clear"){std::cout<<"\033[2J\033[H";return 0;}
 if(cmd=="version"){std::cout<<"\033[1;36mBlueHat Linux\033[0m | x86_64 | source-built\n";return 0;}
 std::cerr<<"Usage: bluehat-ui [banner|clear|version]\n";return 2;
}