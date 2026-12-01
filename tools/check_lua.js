const lp=require('luaparse'),fs=require('fs');let bad=0;
for(const f of process.argv.slice(2)){try{lp.parse(fs.readFileSync(f,'utf8'),{luaVersion:'5.2'});console.log('OK  '+f)}catch(e){bad++;console.log('ERR '+f+': '+e.message)}}
process.exit(bad?1:0);
