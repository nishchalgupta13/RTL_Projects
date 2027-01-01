module RegFile #(parameter WIDTH = 16, DEPTH = 8, ADDR = 3 )
(input wire             clk,
input wire             rst,
input wire             WrEn,
input wire             RdEn,
input wire [ADDR-1:0]  Address,
input wire [WIDTH-1:0] WrData,
output reg [WIDTH-1:0] RdData);

integer I ; 
  
reg [WIDTH-1:0] regArr [DEPTH-1:0] ;    

always @(posedge clk or negedge rst)
 begin
   if(!rst)  
     begin
      RdData <= 0;
      for (I=0 ; I < DEPTH ; I = I +1)
        begin
          regArr[I] <= 0 ;
        end
     end
   else if (WrEn && !RdEn) // Register Write Operation
     begin
      regArr[Address] <= WrData ;
     end
   else if (RdEn && !WrEn) // Register Read Operation
     begin    
       RdData <= regArr[Address] ;
     end        
  end
endmodule
