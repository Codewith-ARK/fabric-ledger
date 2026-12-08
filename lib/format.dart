String currencyLabel='Rs.';
String formatPaisa(num value){final parts=(value.abs()/100).toStringAsFixed(2).split('.');final raw=parts[0];final grouped=StringBuffer();for(var i=0;i<raw.length;i++){if(i>0&&(raw.length-i)%3==0)grouped.write(',');grouped.write(raw[i]);}return '$currencyLabel ${value<0?'-':''}$grouped.${parts[1]}';}
