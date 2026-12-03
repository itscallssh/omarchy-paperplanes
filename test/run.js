const fs=require("fs"),path=require("path");
module.exports=function(file,names){const src=fs.readFileSync(path.join(__dirname,"..",file),"utf8").replace(".pragma library","");const o={};new Function("exports",src+";Object.assign(exports,{"+names.join(",")+"})")(o);return o}
