// Included INSIDE a module body. PE ids are row-major in the 4x4 grid (same numbering as the original
// muqarnas_route_unit, SIDE=4, DOMAIN_SIZE=2). Tile-local index (loc): 0=top-left 1=top-right 2=bottom-left 3=bottom-right.
function integer mq_dom;  input integer pe;
  begin mq_dom = (((pe >> 2) >> 1) << 1) + ((pe & 3) >> 1); end
endfunction
function integer mq_loc;  input integer pe;
  begin mq_loc = (((pe >> 2) & 1) << 1) + (pe & 1); end
endfunction
function integer mq_pe;   input integer d; input integer l;
  begin mq_pe = ((((d >> 1) << 1) + (l >> 1)) * 4) + ((d & 1) << 1) + (l & 1); end
endfunction
