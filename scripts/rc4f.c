#include <stdio.h>
#include <string.h>
int main(int argc,char**argv){
    if(argc<4){fprintf(stderr,"usage: %s keyhex in out\n",argv[0]);return 2;}
    if(strlen(argv[1])%2||strlen(argv[1])/2<1||strlen(argv[1])/2>128){fprintf(stderr,"keylaenge\n");return 2;}
    unsigned char S[256],k[128]; int kl=strlen(argv[1])/2;
    for(int i=0;i<kl;i++){unsigned v; if(sscanf(argv[1]+2*i,"%2x",&v)!=1){fprintf(stderr,"key hex\n");return 2;} k[i]=(unsigned char)v;}
    for(int i=0;i<256;i++) S[i]=(unsigned char)i;
    int j=0;
    for(int i=0;i<256;i++){j=(j+S[i]+k[i%kl])&0xFF; unsigned char t=S[i]; S[i]=S[j]; S[j]=t;}
    j=0;
    FILE*fi=fopen(argv[2],"rb"); FILE*fo=fopen(argv[3],"wb");
    if(!fi||!fo){perror("open");return 1;}
    int i=0,c;
    while((c=fgetc(fi))!=EOF){
        i=(i+1)&0xFF; unsigned char Si=S[i]; j=(j+Si)&0xFF; unsigned char Sj=S[j];
        S[i]=Sj; S[j]=Si;
        unsigned char t1=(unsigned char)((Si+Sj)&0xFF);
        unsigned char i1=(unsigned char)(((i<<5)^(j>>3))&0xFF);
        unsigned char i2=(unsigned char)(((j<<5)^(i>>3))&0xFF);
        unsigned char mix=(unsigned char)(((S[i2]+S[i1])^0xAA)&0xFF);
        unsigned char ks=(unsigned char)(((S[t1]+S[mix])&0xFF) ^ S[(Sj+j)&0xFF]);
        fputc(c^ks,fo);
    }
    fclose(fi); fclose(fo); return 0;
}
